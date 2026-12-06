/*
 * Raw-input UDP bridge for Two Mice Climbing (zero-dependency native C).
 *
 * Reads per-device relative motion and button events directly from connected
 * physical mice (via evdev on Linux or Win32 WM_INPUT on Windows) and streams
 * compact JSON packets over local UDP to Godot's DualMouseInput autoload.
 *
 * Protocol (identical to tools/dual_mouse_bridge.py):
 *   Heartbeat (0.5s): {"t":"hb","devices":[{"id":"...","name":"..."}]}
 *   Motion:           {"t":"m","id":"...","dx":12,"dy":-4}
 *   Button:           {"t":"b","id":"...","btn":"left|right|middle","down":true|false}
 */

#ifdef __linux__
#ifndef _POSIX_C_SOURCE
#define _POSIX_C_SOURCE 200809L
#endif
#endif

#include <ctype.h>
#include <errno.h>
#include <stdbool.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#ifdef _WIN32
#define WIN32_LEAN_AND_MEAN
#include <winsock2.h>
#include <ws2tcpip.h>
#include <windows.h>
#elif defined(__linux__)
#include <arpa/inet.h>
#include <dirent.h>
#include <fcntl.h>
#include <linux/input.h>
#include <netdb.h>
#include <poll.h>
#include <signal.h>
#include <sys/ioctl.h>
#include <sys/socket.h>
#include <sys/types.h>
#include <time.h>
#include <unistd.h>
#endif

#define DEFAULT_HOST "127.0.0.1"
#define DEFAULT_PORT 4242
#define HEARTBEAT_INTERVAL_MS 500
#define RESCAN_INTERVAL_MS 2000

typedef struct {
    const char *host;
    int port;
    bool list_only;
    bool wait_for_devices;
    bool verbose;
} BridgeConfig;

/* -------------------------------------------------------------------------
 * Dynamic string buffer with RFC 8259 JSON escaping
 * ------------------------------------------------------------------------- */

typedef struct {
    char *data;
    size_t len;
    size_t cap;
    bool oom;
} JsonBuf;

static void jbuf_init(JsonBuf *jb) {
    jb->cap = 512;
    jb->len = 0;
    jb->oom = false;
    jb->data = (char *)malloc(jb->cap);
    if (!jb->data) {
        jb->cap = 0;
        jb->oom = true;
    } else {
        jb->data[0] = '\0';
    }
}

static void jbuf_free(JsonBuf *jb) {
    free(jb->data);
    jb->data = NULL;
    jb->len = 0;
    jb->cap = 0;
    jb->oom = false;
}

static void jbuf_reset(JsonBuf *jb) {
    jb->len = 0;
    if (jb->data) {
        jb->data[0] = '\0';
    }
}

static bool jbuf_reserve(JsonBuf *jb, size_t extra) {
    if (jb->oom) {
        return false;
    }
    size_t needed = jb->len + extra + 1;
    if (needed <= jb->cap) {
        return true;
    }
    size_t new_cap = jb->cap ? jb->cap : 512;
    while (new_cap < needed) {
        new_cap *= 2;
    }
    char *next = (char *)realloc(jb->data, new_cap);
    if (!next) {
        jb->oom = true;
        return false;
    }
    jb->data = next;
    jb->cap = new_cap;
    return true;
}

static void jbuf_append_bytes(JsonBuf *jb, const char *s, size_t n) {
    if (!jbuf_reserve(jb, n)) {
        return;
    }
    memcpy(jb->data + jb->len, s, n);
    jb->len += n;
    jb->data[jb->len] = '\0';
}

static void jbuf_append_str(JsonBuf *jb, const char *s) {
    jbuf_append_bytes(jb, s, strlen(s));
}

static void jbuf_append_char(JsonBuf *jb, char c) {
    if (!jbuf_reserve(jb, 1)) {
        return;
    }
    jb->data[jb->len++] = c;
    jb->data[jb->len] = '\0';
}

static void jbuf_append_int(JsonBuf *jb, long long value) {
    char tmp[64];
    int n = snprintf(tmp, sizeof(tmp), "%lld", value);
    if (n > 0) {
        jbuf_append_bytes(jb, tmp, (size_t)n);
    }
}

static void jbuf_append_json_string(JsonBuf *jb, const char *s) {
    jbuf_append_char(jb, '"');
    if (s) {
        for (const unsigned char *p = (const unsigned char *)s; *p != '\0'; ++p) {
            unsigned char ch = *p;
            switch (ch) {
                case '"':  jbuf_append_str(jb, "\\\""); break;
                case '\\': jbuf_append_str(jb, "\\\\"); break;
                case '\b': jbuf_append_str(jb, "\\b"); break;
                case '\f': jbuf_append_str(jb, "\\f"); break;
                case '\n': jbuf_append_str(jb, "\\n"); break;
                case '\r': jbuf_append_str(jb, "\\r"); break;
                case '\t': jbuf_append_str(jb, "\\t"); break;
                default:
                    if (ch < 0x20) {
                        char esc[8];
                        snprintf(esc, sizeof(esc), "\\u%04x", (unsigned int)ch);
                        jbuf_append_str(jb, esc);
                    } else {
                        jbuf_append_char(jb, (char)ch);
                    }
                    break;
            }
        }
    }
    jbuf_append_char(jb, '"');
}

/* -------------------------------------------------------------------------
 * CLI argument parsing
 * ------------------------------------------------------------------------- */

static void print_usage(const char *prog) {
    fprintf(
        stderr,
        "Usage: %s [--host <ip>] [--port <num>] [--list] [--wait] [--verbose]\n"
        "  --host <ip>   Target UDP host (default: %s)\n"
        "  --port <num>  Target UDP port (default: %d)\n"
        "  --list        List detected mouse devices and exit\n"
        "  --wait        Keep waiting on Linux even if no mouse is initially readable\n"
        "  --verbose     Print sent motion and button JSON packets to stdout\n",
        prog,
        DEFAULT_HOST,
        DEFAULT_PORT
    );
}

static bool parse_args(int argc, char **argv, BridgeConfig *cfg, bool *showed_help) {
    cfg->host = DEFAULT_HOST;
    cfg->port = DEFAULT_PORT;
    cfg->list_only = false;
    cfg->wait_for_devices = false;
    cfg->verbose = false;
    *showed_help = false;

    for (int i = 1; i < argc; ++i) {
        const char *arg = argv[i];
        if (strcmp(arg, "--host") == 0) {
            if (i + 1 >= argc) {
                fprintf(stderr, "Error: --host requires an argument.\n");
                return false;
            }
            cfg->host = argv[++i];
        } else if (strcmp(arg, "--port") == 0) {
            if (i + 1 >= argc) {
                fprintf(stderr, "Error: --port requires an argument.\n");
                return false;
            }
            char *endptr = NULL;
            long val = strtol(argv[++i], &endptr, 10);
            if (!endptr || *endptr != '\0' || val < 1 || val > 65535) {
                fprintf(stderr, "Error: --port must be an integer between 1 and 65535.\n");
                return false;
            }
            cfg->port = (int)val;
        } else if (strcmp(arg, "--list") == 0) {
            cfg->list_only = true;
        } else if (strcmp(arg, "--wait") == 0) {
            cfg->wait_for_devices = true;
        } else if (strcmp(arg, "--verbose") == 0) {
            cfg->verbose = true;
        } else if (strcmp(arg, "--help") == 0 || strcmp(arg, "-h") == 0) {
            print_usage(argv[0]);
            *showed_help = true;
            return true;
        } else {
            fprintf(stderr, "Error: Unknown argument '%s'.\n", arg);
            print_usage(argv[0]);
            return false;
        }
    }
    return true;
}

/* =========================================================================
 * LINUX BACKEND (evdev + poll + POSIX UDP)
 * ========================================================================= */
#ifdef __linux__

#define MAX_TRACKED_MICE 64
#define MAX_DEV_PATHS 256
#define DEV_PATH_MAX 300
#define BIT_IS_SET(arr, bit) (((arr)[(bit) / 8] >> ((bit) % 8)) & 1)

typedef struct {
    int fd;
    char path[DEV_PATH_MAX];
    char device_id[384];
    char name[256];
    int dx;
    int dy;
} LinuxMouse;

typedef struct {
    int sock_fd;
    struct sockaddr_storage dest_addr;
    socklen_t dest_len;
    bool verbose;
} LinuxUdpSender;

static volatile sig_atomic_t g_running = 1;

static void linux_signal_handler(int sig) {
    (void)sig;
    g_running = 0;
}

static uint64_t linux_monotonic_ms(void) {
    struct timespec ts;
    clock_gettime(CLOCK_MONOTONIC, &ts);
    return (uint64_t)ts.tv_sec * 1000ULL + (uint64_t)(ts.tv_nsec / 1000000L);
}

static bool linux_udp_init(LinuxUdpSender *sender, const char *host, int port, bool verbose) {
    memset(sender, 0, sizeof(*sender));
    sender->sock_fd = -1;
    sender->verbose = verbose;

    char port_str[16];
    snprintf(port_str, sizeof(port_str), "%d", port);

    struct addrinfo hints;
    memset(&hints, 0, sizeof(hints));
    hints.ai_family = AF_INET;
    hints.ai_socktype = SOCK_DGRAM;

    struct addrinfo *res = NULL;
    int rc = getaddrinfo(host, port_str, &hints, &res);
    if (rc != 0 || !res) {
        fprintf(stderr, "[Bridge] Failed to resolve %s:%d: %s\n", host, port, gai_strerror(rc));
        return false;
    }

    int fd = socket(res->ai_family, res->ai_socktype, res->ai_protocol);
    if (fd < 0) {
        fprintf(stderr, "[Bridge] socket() failed: %s\n", strerror(errno));
        freeaddrinfo(res);
        return false;
    }

    sender->sock_fd = fd;
    memcpy(&sender->dest_addr, res->ai_addr, res->ai_addrlen);
    sender->dest_len = (socklen_t)res->ai_addrlen;
    freeaddrinfo(res);
    return true;
}

static void linux_udp_close(LinuxUdpSender *sender) {
    if (sender->sock_fd >= 0) {
        close(sender->sock_fd);
        sender->sock_fd = -1;
    }
}

static void linux_udp_send(LinuxUdpSender *sender, const char *payload, size_t len, bool is_hb) {
    if (sender->sock_fd < 0 || !payload || len == 0) {
        return;
    }
    ssize_t sent = sendto(
        sender->sock_fd,
        payload,
        len,
        0,
        (const struct sockaddr *)&sender->dest_addr,
        sender->dest_len
    );
    if (sent < 0 && sender->verbose) {
        fprintf(stderr, "[UDP error] %s\n", strerror(errno));
    }
    if (sender->verbose && !is_hb) {
        printf("-> %.*s\n", (int)len, payload);
        fflush(stdout);
    }
}

static void trim_inplace(char *s) {
    if (!s) {
        return;
    }
    size_t len = strlen(s);
    size_t start = 0;
    while (start < len && isspace((unsigned char)s[start])) {
        start++;
    }
    size_t end = len;
    while (end > start && isspace((unsigned char)s[end - 1])) {
        end--;
    }
    if (start > 0) {
        memmove(s, s + start, end - start);
    }
    s[end - start] = '\0';
}

static bool linux_probe_mouse_fd(int fd, const char *path, char *out_id, size_t id_sz, char *out_name, size_t name_sz) {
    unsigned char ev_bits[(EV_MAX / 8) + 1];
    unsigned char rel_bits[(REL_MAX / 8) + 1];
    unsigned char key_bits[(KEY_MAX / 8) + 1];
    memset(ev_bits, 0, sizeof(ev_bits));
    memset(rel_bits, 0, sizeof(rel_bits));
    memset(key_bits, 0, sizeof(key_bits));

    if (ioctl(fd, EVIOCGBIT(0, sizeof(ev_bits)), ev_bits) < 0) {
        return false;
    }
    if (!BIT_IS_SET(ev_bits, EV_REL) || !BIT_IS_SET(ev_bits, EV_KEY)) {
        return false;
    }

    if (ioctl(fd, EVIOCGBIT(EV_REL, sizeof(rel_bits)), rel_bits) < 0) {
        return false;
    }
    if (!BIT_IS_SET(rel_bits, REL_X) || !BIT_IS_SET(rel_bits, REL_Y)) {
        return false;
    }

    if (ioctl(fd, EVIOCGBIT(EV_KEY, sizeof(key_bits)), key_bits) < 0) {
        return false;
    }
    if (!BIT_IS_SET(key_bits, BTN_LEFT)) {
        return false;
    }

    char name_buf[256];
    memset(name_buf, 0, sizeof(name_buf));
    if (ioctl(fd, EVIOCGNAME(sizeof(name_buf) - 1), name_buf) < 0 || name_buf[0] == '\0') {
        snprintf(name_buf, sizeof(name_buf), "Unknown Mouse");
    }

    char phys_buf[256];
    memset(phys_buf, 0, sizeof(phys_buf));
    if (ioctl(fd, EVIOCGPHYS(sizeof(phys_buf) - 1), phys_buf) < 0) {
        phys_buf[0] = '\0';
    }
    trim_inplace(phys_buf);

    struct input_id id_info;
    memset(&id_info, 0, sizeof(id_info));
    if (ioctl(fd, EVIOCGID, &id_info) < 0) {
        id_info.vendor = 0;
        id_info.product = 0;
    }

    const char *anchor = (phys_buf[0] != '\0') ? phys_buf : path;
    snprintf(
        out_id,
        id_sz,
        "evdev:%s|%04x:%04x",
        anchor,
        (unsigned int)id_info.vendor,
        (unsigned int)id_info.product
    );
    snprintf(out_name, name_sz, "%s", name_buf);
    return true;
}

static void linux_print_permission_help(int perm_errors) {
    fprintf(
        stderr,
        "\n[PERMISSION_DENIED] No readable mouse devices found under /dev/input/event*.\n"
    );
    if (perm_errors > 0) {
        fprintf(
            stderr,
            "Skipped %d input device node(s) due to insufficient read permissions.\n",
            perm_errors
        );
    }
    fprintf(
        stderr,
        "\nTo grant persistent read access to your user (recommended):\n"
        "  sudo usermod -aG input $USER\n"
        "  # Then log out and log back in (or reboot).\n\n"
        "Or run immediately with root permissions for testing:\n"
        "  sudo ./tools/bin/dual_mouse_bridge_linux\n\n"
        "Alternatively, use the built-in 1-Mouse Test Mode inside the game.\n\n"
    );
}

static int compare_paths(const void *a, const void *b) {
    const char *sa = *(const char *const *)a;
    const char *sb = *(const char *const *)b;
    return strcmp(sa, sb);
}

static int linux_collect_event_paths(char paths[][DEV_PATH_MAX], int max_paths) {
    DIR *dir = opendir("/dev/input");
    if (!dir) {
        return 0;
    }
    int count = 0;
    struct dirent *ent = NULL;
    while ((ent = readdir(dir)) != NULL && count < max_paths) {
        if (strncmp(ent->d_name, "event", 5) == 0 && isdigit((unsigned char)ent->d_name[5])) {
            snprintf(paths[count], DEV_PATH_MAX, "/dev/input/%.255s", ent->d_name);
            count++;
        }
    }
    closedir(dir);

    /* Sort paths for deterministic ordering */
    const char *ptrs[MAX_DEV_PATHS];
    char sorted[MAX_DEV_PATHS][DEV_PATH_MAX];
    int limit = count < MAX_DEV_PATHS ? count : MAX_DEV_PATHS;
    for (int i = 0; i < limit; ++i) {
        ptrs[i] = paths[i];
    }
    qsort(ptrs, (size_t)limit, sizeof(ptrs[0]), compare_paths);
    for (int i = 0; i < limit; ++i) {
        memcpy(sorted[i], ptrs[i], DEV_PATH_MAX);
        sorted[i][DEV_PATH_MAX - 1] = '\0';
    }
    for (int i = 0; i < limit; ++i) {
        memcpy(paths[i], sorted[i], DEV_PATH_MAX);
        paths[i][DEV_PATH_MAX - 1] = '\0';
    }
    return limit;
}

static int linux_find_tracked_by_path(const LinuxMouse *mice, int count, const char *path) {
    for (int i = 0; i < count; ++i) {
        if (strcmp(mice[i].path, path) == 0) {
            return i;
        }
    }
    return -1;
}

static bool linux_path_in_list(char paths[][DEV_PATH_MAX], int count, const char *path) {
    for (int i = 0; i < count; ++i) {
        if (strcmp(paths[i], path) == 0) {
            return true;
        }
    }
    return false;
}

static void linux_remove_mouse(LinuxMouse *mice, int *count, int idx, const char *reason) {
    if (idx < 0 || idx >= *count) {
        return;
    }
    printf("[Bridge] Device %s: %s (%s)\n", reason, mice[idx].name, mice[idx].device_id);
    fflush(stdout);
    if (mice[idx].fd >= 0) {
        close(mice[idx].fd);
    }
    for (int i = idx; i + 1 < *count; ++i) {
        mice[i] = mice[i + 1];
    }
    (*count)--;
}

static int linux_sync_devices(LinuxMouse *mice, int *mouse_count) {
    char paths[MAX_DEV_PATHS][DEV_PATH_MAX];
    int path_count = linux_collect_event_paths(paths, MAX_DEV_PATHS);
    int perm_errors = 0;

    /* Remove tracked mice whose device node vanished */
    for (int i = *mouse_count - 1; i >= 0; --i) {
        if (!linux_path_in_list(paths, path_count, mice[i].path)) {
            linux_remove_mouse(mice, mouse_count, i, "disconnected");
        }
    }

    /* Probe newly discovered event nodes */
    for (int i = 0; i < path_count; ++i) {
        if (linux_find_tracked_by_path(mice, *mouse_count, paths[i]) >= 0) {
            continue;
        }
        int fd = open(paths[i], O_RDONLY | O_NONBLOCK);
        if (fd < 0) {
            if (errno == EACCES || errno == EPERM) {
                perm_errors++;
            }
            continue;
        }
        char dev_id[384];
        char dev_name[256];
        if (linux_probe_mouse_fd(fd, paths[i], dev_id, sizeof(dev_id), dev_name, sizeof(dev_name))) {
            if (*mouse_count < MAX_TRACKED_MICE) {
                LinuxMouse *m = &mice[*mouse_count];
                memset(m, 0, sizeof(*m));
                m->fd = fd;
                memcpy(m->path, paths[i], sizeof(m->path));
                m->path[sizeof(m->path) - 1] = '\0';
                snprintf(m->device_id, sizeof(m->device_id), "%.383s", dev_id);
                snprintf(m->name, sizeof(m->name), "%.255s", dev_name);
                (*mouse_count)++;
                printf("[Bridge] Mouse active: %s (%s)\n", m->name, m->device_id);
                fflush(stdout);
            } else {
                close(fd);
            }
        } else {
            close(fd);
        }
    }

    return perm_errors;
}

static void linux_send_heartbeat(LinuxUdpSender *sender, const LinuxMouse *mice, int mouse_count, JsonBuf *jb) {
    jbuf_reset(jb);
    jbuf_append_str(jb, "{\"t\":\"hb\",\"devices\":[");
    for (int i = 0; i < mouse_count; ++i) {
        if (i > 0) {
            jbuf_append_char(jb, ',');
        }
        jbuf_append_str(jb, "{\"id\":");
        jbuf_append_json_string(jb, mice[i].device_id);
        jbuf_append_str(jb, ",\"name\":");
        jbuf_append_json_string(jb, mice[i].name);
        jbuf_append_char(jb, '}');
    }
    jbuf_append_str(jb, "]}");
    if (!jb->oom) {
        linux_udp_send(sender, jb->data, jb->len, true);
    }
}

static void linux_send_motion(LinuxUdpSender *sender, const char *dev_id, int dx, int dy, JsonBuf *jb) {
    jbuf_reset(jb);
    jbuf_append_str(jb, "{\"t\":\"m\",\"id\":");
    jbuf_append_json_string(jb, dev_id);
    jbuf_append_str(jb, ",\"dx\":");
    jbuf_append_int(jb, dx);
    jbuf_append_str(jb, ",\"dy\":");
    jbuf_append_int(jb, dy);
    jbuf_append_char(jb, '}');
    if (!jb->oom) {
        linux_udp_send(sender, jb->data, jb->len, false);
    }
}

static void linux_send_button(LinuxUdpSender *sender, const char *dev_id, const char *btn, bool down, JsonBuf *jb) {
    jbuf_reset(jb);
    jbuf_append_str(jb, "{\"t\":\"b\",\"id\":");
    jbuf_append_json_string(jb, dev_id);
    jbuf_append_str(jb, ",\"btn\":");
    jbuf_append_json_string(jb, btn);
    jbuf_append_str(jb, ",\"down\":");
    jbuf_append_str(jb, down ? "true" : "false");
    jbuf_append_char(jb, '}');
    if (!jb->oom) {
        linux_udp_send(sender, jb->data, jb->len, false);
    }
}

static int run_linux(const BridgeConfig *cfg) {
    if (cfg->list_only) {
        char paths[MAX_DEV_PATHS][DEV_PATH_MAX];
        int path_count = linux_collect_event_paths(paths, MAX_DEV_PATHS);
        int perm_errors = 0;
        int found = 0;

        char found_lines[MAX_TRACKED_MICE][1024];
        for (int i = 0; i < path_count; ++i) {
            int fd = open(paths[i], O_RDONLY | O_NONBLOCK);
            if (fd < 0) {
                if (errno == EACCES || errno == EPERM) {
                    perm_errors++;
                }
                continue;
            }
            char dev_id[384];
            char dev_name[256];
            if (linux_probe_mouse_fd(fd, paths[i], dev_id, sizeof(dev_id), dev_name, sizeof(dev_name))) {
                if (found < MAX_TRACKED_MICE) {
                    snprintf(
                        found_lines[found],
                        sizeof(found_lines[found]),
                        "  - %.255s | path=%.299s | id=%.383s",
                        dev_name,
                        paths[i],
                        dev_id
                    );
                    found++;
                }
            }
            close(fd);
        }

        if (found == 0) {
            printf("No readable mouse devices found.\n");
            if (perm_errors > 0) {
                linux_print_permission_help(perm_errors);
                return 1;
            }
            return 0;
        }
        printf("Detected mice (%d):\n", found);
        for (int i = 0; i < found; ++i) {
            printf("%s\n", found_lines[i]);
        }
        return 0;
    }

    struct sigaction sa;
    memset(&sa, 0, sizeof(sa));
    sa.sa_handler = linux_signal_handler;
    sigemptyset(&sa.sa_mask);
    sa.sa_flags = 0;
    sigaction(SIGINT, &sa, NULL);
    sigaction(SIGTERM, &sa, NULL);

    LinuxUdpSender sender;
    if (!linux_udp_init(&sender, cfg->host, cfg->port, cfg->verbose)) {
        return 1;
    }

    LinuxMouse mice[MAX_TRACKED_MICE];
    int mouse_count = 0;

    printf("[Bridge] Starting Linux evdev UDP bridge -> %s:%d\n", cfg->host, cfg->port);
    fflush(stdout);

    int initial_perm_errors = linux_sync_devices(mice, &mouse_count);
    if (mouse_count == 0) {
        if (initial_perm_errors > 0 && !cfg->wait_for_devices) {
            linux_print_permission_help(initial_perm_errors);
            linux_udp_close(&sender);
            return 1;
        }
        if (initial_perm_errors > 0) {
            linux_print_permission_help(initial_perm_errors);
        } else {
            printf("[Bridge] No mouse found yet -- waiting for devices (--wait)...\n");
            fflush(stdout);
        }
    }

    JsonBuf jb;
    jbuf_init(&jb);

    uint64_t last_hb = 0;
    uint64_t last_scan = linux_monotonic_ms();

    while (g_running) {
        uint64_t now = linux_monotonic_ms();
        if (last_hb == 0 || (now - last_hb) >= HEARTBEAT_INTERVAL_MS) {
            linux_send_heartbeat(&sender, mice, mouse_count, &jb);
            last_hb = now;
        }
        if ((now - last_scan) >= RESCAN_INTERVAL_MS) {
            linux_sync_devices(mice, &mouse_count);
            last_scan = now;
        }

        struct pollfd pfds[MAX_TRACKED_MICE];
        for (int i = 0; i < mouse_count; ++i) {
            pfds[i].fd = mice[i].fd;
            pfds[i].events = POLLIN;
            pfds[i].revents = 0;
        }

        int ready = poll(pfds, (nfds_t)mouse_count, 200);
        if (ready < 0) {
            if (errno == EINTR) {
                continue;
            }
            fprintf(stderr, "[Bridge] poll() error: %s\n", strerror(errno));
            break;
        }
        if (ready == 0) {
            continue;
        }

        /* Iterate backwards so removing a disconnected device stays safe */
        for (int i = mouse_count - 1; i >= 0; --i) {
            if (pfds[i].revents == 0) {
                continue;
            }
            bool disconnected = false;
            if (pfds[i].revents & (POLLERR | POLLHUP | POLLNVAL)) {
                disconnected = true;
            } else if (pfds[i].revents & POLLIN) {
                struct input_event events[64];
                for (;;) {
                    ssize_t nbytes = read(mice[i].fd, events, sizeof(events));
                    if (nbytes < 0) {
                        if (errno == EAGAIN || errno == EWOULDBLOCK) {
                            break;
                        }
                        if (errno == EINTR) {
                            continue;
                        }
                        disconnected = true;
                        break;
                    }
                    if (nbytes == 0) {
                        disconnected = true;
                        break;
                    }

                    size_t num_ev = (size_t)nbytes / sizeof(struct input_event);
                    for (size_t e = 0; e < num_ev; ++e) {
                        const struct input_event *ev = &events[e];
                        if (ev->type == EV_REL) {
                            if (ev->code == REL_X) {
                                mice[i].dx += ev->value;
                            } else if (ev->code == REL_Y) {
                                mice[i].dy += ev->value;
                            }
                        } else if (ev->type == EV_KEY) {
                            const char *btn_name = NULL;
                            if (ev->code == BTN_LEFT) {
                                btn_name = "left";
                            } else if (ev->code == BTN_RIGHT) {
                                btn_name = "right";
                            } else if (ev->code == BTN_MIDDLE) {
                                btn_name = "middle";
                            }
                            if (btn_name && (ev->value == 0 || ev->value == 1)) {
                                linux_send_button(&sender, mice[i].device_id, btn_name, ev->value == 1, &jb);
                            }
                        } else if (ev->type == EV_SYN) {
                            if (ev->code == SYN_REPORT) {
                                if (mice[i].dx != 0 || mice[i].dy != 0) {
                                    linux_send_motion(&sender, mice[i].device_id, mice[i].dx, mice[i].dy, &jb);
                                    mice[i].dx = 0;
                                    mice[i].dy = 0;
                                }
                            } else if (ev->code == SYN_DROPPED) {
                                mice[i].dx = 0;
                                mice[i].dy = 0;
                            }
                        }
                    }
                }
            }

            if (disconnected) {
                linux_remove_mouse(mice, &mouse_count, i, "removed");
            }
        }
    }

    for (int i = 0; i < mouse_count; ++i) {
        if (mice[i].fd >= 0) {
            close(mice[i].fd);
        }
    }
    jbuf_free(&jb);
    linux_udp_close(&sender);
    printf("[Bridge] Stopped.\n");
    return 0;
}

/* =========================================================================
 * WINDOWS BACKEND (Win32 WM_INPUT Raw Input + Winsock2 UDP)
 * ========================================================================= */
#elif defined(_WIN32)

#define MAX_WIN_MICE 64

typedef struct {
    HANDLE hDevice;
    char device_id[512];
    char name[256];
} WinMouseEntry;

typedef struct {
    SOCKET sock;
    struct sockaddr_storage dest_addr;
    int dest_len;
    bool verbose;
    CRITICAL_SECTION send_lock;
    CRITICAL_SECTION dev_lock;
    WinMouseEntry devices[MAX_WIN_MICE];
    int device_count;
    HANDLE stop_event;
    HWND hwnd;
} WinBridgeState;

static WinBridgeState g_win_state;

static bool win_udp_init(WinBridgeState *st, const char *host, int port, bool verbose) {
    WSADATA wsa;
    if (WSAStartup(MAKEWORD(2, 2), &wsa) != 0) {
        fprintf(stderr, "[Bridge] WSAStartup failed.\n");
        return false;
    }

    char port_str[16];
    snprintf(port_str, sizeof(port_str), "%d", port);

    struct addrinfo hints;
    memset(&hints, 0, sizeof(hints));
    hints.ai_family = AF_INET;
    hints.ai_socktype = SOCK_DGRAM;

    struct addrinfo *res = NULL;
    if (getaddrinfo(host, port_str, &hints, &res) != 0 || !res) {
        fprintf(stderr, "[Bridge] Failed to resolve %s:%d.\n", host, port);
        WSACleanup();
        return false;
    }

    SOCKET s = socket(res->ai_family, res->ai_socktype, res->ai_protocol);
    if (s == INVALID_SOCKET) {
        fprintf(stderr, "[Bridge] socket() failed.\n");
        freeaddrinfo(res);
        WSACleanup();
        return false;
    }

    st->sock = s;
    memcpy(&st->dest_addr, res->ai_addr, res->ai_addrlen);
    st->dest_len = (int)res->ai_addrlen;
    st->verbose = verbose;
    freeaddrinfo(res);
    return true;
}

static void win_udp_send(WinBridgeState *st, const char *payload, size_t len, bool is_hb) {
    if (st->sock == INVALID_SOCKET || !payload || len == 0) {
        return;
    }
    EnterCriticalSection(&st->send_lock);
    int sent = sendto(
        st->sock,
        payload,
        (int)len,
        0,
        (const struct sockaddr *)&st->dest_addr,
        st->dest_len
    );
    if (sent == SOCKET_ERROR && st->verbose) {
        fprintf(stderr, "[UDP error] WSA error %d\n", WSAGetLastError());
    }
    if (st->verbose && !is_hb) {
        printf("-> %.*s\n", (int)len, payload);
        fflush(stdout);
    }
    LeaveCriticalSection(&st->send_lock);
}

static void win_get_device_identity(HANDLE hDevice, char *out_id, size_t id_sz, char *out_name, size_t name_sz) {
    if (!hDevice) {
        snprintf(out_id, id_sz, "winraw:virtual");
        snprintf(out_name, name_sz, "Virtual Mouse");
        return;
    }

    UINT wchar_count = 0;
    GetRawInputDeviceInfoW(hDevice, RIDI_DEVICENAME, NULL, &wchar_count);
    if (wchar_count > 0) {
        WCHAR *wbuf = (WCHAR *)calloc((size_t)wchar_count + 1, sizeof(WCHAR));
        if (wbuf) {
            UINT copied = GetRawInputDeviceInfoW(hDevice, RIDI_DEVICENAME, wbuf, &wchar_count);
            if (copied > 0 && copied != (UINT)-1 && wbuf[0] != L'\0') {
                char utf8_raw[480];
                int n = WideCharToMultiByte(
                    CP_UTF8, 0, wbuf, -1, utf8_raw, (int)sizeof(utf8_raw), NULL, NULL
                );
                free(wbuf);
                if (n > 0) {
                    snprintf(out_id, id_sz, "winraw:%s", utf8_raw);
                    const char *hash1 = strchr(utf8_raw, '#');
                    if (hash1) {
                        hash1++;
                        const char *hash2 = strchr(hash1, '#');
                        size_t seg_len = hash2 ? (size_t)(hash2 - hash1) : strlen(hash1);
                        char short_name[192];
                        if (seg_len >= sizeof(short_name)) {
                            seg_len = sizeof(short_name) - 1;
                        }
                        memcpy(short_name, hash1, seg_len);
                        short_name[seg_len] = '\0';
                        snprintf(out_name, name_sz, "Mouse (%s)", short_name);
                    } else {
                        snprintf(out_name, name_sz, "Mouse (%s)", utf8_raw);
                    }
                    return;
                }
            } else {
                free(wbuf);
            }
        }
    }

    uintptr_t hval = (uintptr_t)hDevice;
    snprintf(out_id, id_sz, "winraw:%llu", (unsigned long long)hval);
    snprintf(out_name, name_sz, "Mouse #%llu", (unsigned long long)hval);
}

static int win_enumerate_mice(WinMouseEntry *out_list, int max_count) {
    UINT count = 0;
    if (GetRawInputDeviceList(NULL, &count, sizeof(RAWINPUTDEVICELIST)) != 0 || count == 0) {
        return 0;
    }
    RAWINPUTDEVICELIST *arr = (RAWINPUTDEVICELIST *)calloc(count, sizeof(RAWINPUTDEVICELIST));
    if (!arr) {
        return 0;
    }
    UINT copied = GetRawInputDeviceList(arr, &count, sizeof(RAWINPUTDEVICELIST));
    int found = 0;
    if (copied != (UINT)-1) {
        for (UINT i = 0; i < copied && found < max_count; ++i) {
            if (arr[i].dwType == RIM_TYPEMOUSE) {
                out_list[found].hDevice = arr[i].hDevice;
                win_get_device_identity(
                    arr[i].hDevice,
                    out_list[found].device_id,
                    sizeof(out_list[found].device_id),
                    out_list[found].name,
                    sizeof(out_list[found].name)
                );
                found++;
            }
        }
    }
    free(arr);
    return found;
}

static void win_lookup_or_register_device(WinBridgeState *st, HANDLE hDevice, char *out_id, size_t id_sz) {
    EnterCriticalSection(&st->dev_lock);
    for (int i = 0; i < st->device_count; ++i) {
        if (st->devices[i].hDevice == hDevice) {
            snprintf(out_id, id_sz, "%s", st->devices[i].device_id);
            LeaveCriticalSection(&st->dev_lock);
            return;
        }
    }

    char dev_id[512];
    char dev_name[256];
    win_get_device_identity(hDevice, dev_id, sizeof(dev_id), dev_name, sizeof(dev_name));
    if (st->device_count < MAX_WIN_MICE) {
        WinMouseEntry *e = &st->devices[st->device_count++];
        e->hDevice = hDevice;
        snprintf(e->device_id, sizeof(e->device_id), "%s", dev_id);
        snprintf(e->name, sizeof(e->name), "%s", dev_name);
    }
    snprintf(out_id, id_sz, "%s", dev_id);
    LeaveCriticalSection(&st->dev_lock);
}

static DWORD WINAPI win_heartbeat_thread(LPVOID param) {
    WinBridgeState *st = (WinBridgeState *)param;
    JsonBuf jb;
    jbuf_init(&jb);

    for (;;) {
        WinMouseEntry snap[MAX_WIN_MICE];
        int count = 0;

        EnterCriticalSection(&st->dev_lock);
        if (st->device_count > 0) {
            count = st->device_count;
            memcpy(snap, st->devices, (size_t)count * sizeof(WinMouseEntry));
        }
        LeaveCriticalSection(&st->dev_lock);

        if (count == 0) {
            count = win_enumerate_mice(snap, MAX_WIN_MICE);
        }

        jbuf_reset(&jb);
        jbuf_append_str(&jb, "{\"t\":\"hb\",\"devices\":[");
        for (int i = 0; i < count; ++i) {
            if (i > 0) {
                jbuf_append_char(&jb, ',');
            }
            jbuf_append_str(&jb, "{\"id\":");
            jbuf_append_json_string(&jb, snap[i].device_id);
            jbuf_append_str(&jb, ",\"name\":");
            jbuf_append_json_string(&jb, snap[i].name);
            jbuf_append_char(&jb, '}');
        }
        jbuf_append_str(&jb, "]}");
        if (!jb.oom) {
            win_udp_send(st, jb.data, jb.len, true);
        }

        if (WaitForSingleObject(st->stop_event, HEARTBEAT_INTERVAL_MS) == WAIT_OBJECT_0) {
            break;
        }
    }

    jbuf_free(&jb);
    return 0;
}

static BOOL WINAPI win_ctrl_handler(DWORD ctrl_type) {
    switch (ctrl_type) {
        case CTRL_C_EVENT:
        case CTRL_BREAK_EVENT:
        case CTRL_CLOSE_EVENT:
            if (g_win_state.stop_event) {
                SetEvent(g_win_state.stop_event);
            }
            if (g_win_state.hwnd) {
                PostMessageW(g_win_state.hwnd, WM_CLOSE, 0, 0);
            }
            return TRUE;
        default:
            return FALSE;
    }
}

static LRESULT CALLBACK win_wnd_proc(HWND hwnd, UINT msg, WPARAM wParam, LPARAM lParam) {
    if (msg == WM_INPUT) {
        UINT dwSize = 0;
        GetRawInputData((HRAWINPUT)lParam, RID_INPUT, NULL, &dwSize, sizeof(RAWINPUTHEADER));
        if (dwSize > 0) {
            unsigned char stack_buf[256];
            unsigned char *buf = (dwSize <= sizeof(stack_buf)) ? stack_buf : (unsigned char *)malloc(dwSize);
            if (buf) {
                if (GetRawInputData((HRAWINPUT)lParam, RID_INPUT, buf, &dwSize, sizeof(RAWINPUTHEADER)) == dwSize) {
                    const RAWINPUT *raw = (const RAWINPUT *)buf;
                    if (raw->header.dwType == RIM_TYPEMOUSE) {
                        char dev_id[512];
                        win_lookup_or_register_device(&g_win_state, raw->header.hDevice, dev_id, sizeof(dev_id));

                        const RAWMOUSE *mouse = &raw->data.mouse;
                        JsonBuf jb;
                        jbuf_init(&jb);

                        if ((mouse->usFlags & MOUSE_MOVE_ABSOLUTE) == 0 &&
                            (mouse->lLastX != 0 || mouse->lLastY != 0)) {
                            jbuf_reset(&jb);
                            jbuf_append_str(&jb, "{\"t\":\"m\",\"id\":");
                            jbuf_append_json_string(&jb, dev_id);
                            jbuf_append_str(&jb, ",\"dx\":");
                            jbuf_append_int(&jb, (long long)mouse->lLastX);
                            jbuf_append_str(&jb, ",\"dy\":");
                            jbuf_append_int(&jb, (long long)mouse->lLastY);
                            jbuf_append_char(&jb, '}');
                            if (!jb.oom) {
                                win_udp_send(&g_win_state, jb.data, jb.len, false);
                            }
                        }

                        USHORT flags = mouse->usButtonFlags;
                        if (flags != 0) {
                            const struct {
                                USHORT mask;
                                const char *name;
                                bool down;
                            } checks[6] = {
                                { RI_MOUSE_LEFT_BUTTON_DOWN,   "left",   true  },
                                { RI_MOUSE_LEFT_BUTTON_UP,     "left",   false },
                                { RI_MOUSE_RIGHT_BUTTON_DOWN,  "right",  true  },
                                { RI_MOUSE_RIGHT_BUTTON_UP,    "right",  false },
                                { RI_MOUSE_MIDDLE_BUTTON_DOWN, "middle", true  },
                                { RI_MOUSE_MIDDLE_BUTTON_UP,   "middle", false },
                            };
                            for (int i = 0; i < 6; ++i) {
                                if (flags & checks[i].mask) {
                                    jbuf_reset(&jb);
                                    jbuf_append_str(&jb, "{\"t\":\"b\",\"id\":");
                                    jbuf_append_json_string(&jb, dev_id);
                                    jbuf_append_str(&jb, ",\"btn\":");
                                    jbuf_append_json_string(&jb, checks[i].name);
                                    jbuf_append_str(&jb, ",\"down\":");
                                    jbuf_append_str(&jb, checks[i].down ? "true" : "false");
                                    jbuf_append_char(&jb, '}');
                                    if (!jb.oom) {
                                        win_udp_send(&g_win_state, jb.data, jb.len, false);
                                    }
                                }
                            }
                        }

                        jbuf_free(&jb);
                    }
                }
                if (buf != stack_buf) {
                    free(buf);
                }
            }
        }
        return 0;
    }
    if (msg == WM_CLOSE) {
        DestroyWindow(hwnd);
        return 0;
    }
    if (msg == WM_DESTROY) {
        PostQuitMessage(0);
        return 0;
    }
    return DefWindowProcW(hwnd, msg, wParam, lParam);
}

static int run_windows(const BridgeConfig *cfg) {
    if (cfg->list_only) {
        WinMouseEntry list[MAX_WIN_MICE];
        int count = win_enumerate_mice(list, MAX_WIN_MICE);
        printf("Detected mice (%d):\n", count);
        for (int i = 0; i < count; ++i) {
            printf("  - %s | id=%s\n", list[i].name, list[i].device_id);
        }
        return 0;
    }

    memset(&g_win_state, 0, sizeof(g_win_state));
    g_win_state.sock = INVALID_SOCKET;
    InitializeCriticalSection(&g_win_state.send_lock);
    InitializeCriticalSection(&g_win_state.dev_lock);

    if (!win_udp_init(&g_win_state, cfg->host, cfg->port, cfg->verbose)) {
        DeleteCriticalSection(&g_win_state.send_lock);
        DeleteCriticalSection(&g_win_state.dev_lock);
        return 1;
    }

    HINSTANCE hInst = GetModuleHandleW(NULL);
    const WCHAR *class_name = L"TwoMiceRawInputBridgeWindow";

    WNDCLASSEXW wc;
    memset(&wc, 0, sizeof(wc));
    wc.cbSize = sizeof(WNDCLASSEXW);
    wc.lpfnWndProc = win_wnd_proc;
    wc.hInstance = hInst;
    wc.lpszClassName = class_name;
    RegisterClassExW(&wc);

    HWND hwnd = CreateWindowExW(
        0, class_name, L"TwoMiceBridge", 0, 0, 0, 0, 0, HWND_MESSAGE, NULL, hInst, NULL
    );
    if (!hwnd) {
        fprintf(stderr, "[Bridge] Failed to create Raw Input message-only window.\n");
        closesocket(g_win_state.sock);
        WSACleanup();
        DeleteCriticalSection(&g_win_state.send_lock);
        DeleteCriticalSection(&g_win_state.dev_lock);
        return 1;
    }
    g_win_state.hwnd = hwnd;

    RAWINPUTDEVICE rid;
    rid.usUsagePage = 0x01;
    rid.usUsage = 0x02;
    rid.dwFlags = RIDEV_INPUTSINK;
    rid.hwndTarget = hwnd;
    if (!RegisterRawInputDevices(&rid, 1, sizeof(RAWINPUTDEVICE))) {
        fprintf(stderr, "[Bridge] RegisterRawInputDevices failed.\n");
        DestroyWindow(hwnd);
        closesocket(g_win_state.sock);
        WSACleanup();
        DeleteCriticalSection(&g_win_state.send_lock);
        DeleteCriticalSection(&g_win_state.dev_lock);
        return 1;
    }

    g_win_state.stop_event = CreateEventW(NULL, TRUE, FALSE, NULL);
    SetConsoleCtrlHandler(win_ctrl_handler, TRUE);

    printf("[Bridge] Starting Windows Raw Input UDP bridge -> %s:%d\n", cfg->host, cfg->port);
    fflush(stdout);

    HANDLE hb_thread = CreateThread(NULL, 0, win_heartbeat_thread, &g_win_state, 0, NULL);

    MSG msg;
    while (GetMessageW(&msg, NULL, 0, 0) > 0) {
        TranslateMessage(&msg);
        DispatchMessageW(&msg);
    }

    if (g_win_state.stop_event) {
        SetEvent(g_win_state.stop_event);
    }
    if (hb_thread) {
        WaitForSingleObject(hb_thread, 2000);
        CloseHandle(hb_thread);
    }
    if (g_win_state.stop_event) {
        CloseHandle(g_win_state.stop_event);
    }
    closesocket(g_win_state.sock);
    WSACleanup();
    DeleteCriticalSection(&g_win_state.send_lock);
    DeleteCriticalSection(&g_win_state.dev_lock);
    printf("[Bridge] Stopped.\n");
    return 0;
}

#endif

int main(int argc, char **argv) {
    BridgeConfig cfg;
    bool showed_help = false;
    if (!parse_args(argc, argv, &cfg, &showed_help)) {
        return 2;
    }
    if (showed_help) {
        return 0;
    }

#ifdef __linux__
    return run_linux(&cfg);
#elif defined(_WIN32)
    return run_windows(&cfg);
#else
    fprintf(
        stderr,
        "Unsupported platform. Supported platforms: Linux (evdev) and Windows (Win32 Raw Input).\n"
    );
    return 1;
#endif
}
