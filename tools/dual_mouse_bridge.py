#!/usr/bin/env python3
"""Raw-input UDP bridge for Two Mice Climbing.

Reads per-device relative motion and button events directly from connected
physical mice (via evdev on Linux or Win32 WM_INPUT on Windows) and streams
compact JSON packets over local UDP to Godot's DualMouseInput autoload.
"""

from __future__ import annotations

import argparse
import json
import os
import selectors
import signal
import socket
import sys
import threading
import time
from dataclasses import dataclass, field
from typing import Dict, List, Optional, Tuple


DEFAULT_HOST = "127.0.0.1"
DEFAULT_PORT = 4242
HEARTBEAT_INTERVAL_SEC = 0.5
RESCAN_INTERVAL_SEC = 2.0


class UdpSender:
    """Thread-safe UDP JSON packet transmitter."""

    def __init__(self, host: str, port: int, verbose: bool = False) -> None:
        self.target = (host, port)
        self.verbose = verbose
        self.sock = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
        self._lock = threading.Lock()

    def send(self, payload: dict) -> None:
        encoded = json.dumps(payload, separators=(",", ":")).encode("utf-8")
        with self._lock:
            try:
                self.sock.sendto(encoded, self.target)
            except OSError as exc:
                if self.verbose:
                    print(f"[UDP error] {exc}", file=sys.stderr)
        if self.verbose and payload.get("t") != "hb":
            print(f"-> {encoded.decode('utf-8')}", flush=True)

    def send_heartbeat(self, devices: List[dict]) -> None:
        self.send({"t": "hb", "devices": devices})

    def close(self) -> None:
        with self._lock:
            self.sock.close()


# ---------------------------------------------------------------------------
# Linux backend (evdev)
# ---------------------------------------------------------------------------


@dataclass
class LinuxMouseState:
    device: object
    device_id: str
    name: str
    path: str
    dx: int = 0
    dy: int = 0
    buttons: Dict[str, bool] = field(default_factory=dict)


def _linux_make_device_id(dev: object) -> str:
    phys = (getattr(dev, "phys", "") or "").strip()
    info = dev.info
    vid_pid = f"{info.vendor:04x}:{info.product:04x}"
    anchor = phys if phys else dev.path
    return f"evdev:{anchor}|{vid_pid}"


def _linux_is_mouse(dev: object, ecodes: object) -> bool:
    try:
        caps = dev.capabilities(verbose=False)
    except OSError:
        return False
    rel_caps = caps.get(ecodes.EV_REL, [])
    key_caps = caps.get(ecodes.EV_KEY, [])
    has_xy = ecodes.REL_X in rel_caps and ecodes.REL_Y in rel_caps
    has_left_btn = ecodes.BTN_LEFT in key_caps
    return has_xy and has_left_btn


def _linux_scan_mice() -> Tuple[List[Tuple[object, str]], int]:
    """Return ([(InputDevice, stable_id)], permission_errors)."""
    import evdev
    from evdev import ecodes

    found: List[Tuple[object, str]] = []
    permission_errors = 0
    for path in sorted(evdev.list_devices()):
        dev = None
        try:
            dev = evdev.InputDevice(path)
            if _linux_is_mouse(dev, ecodes):
                found.append((dev, _linux_make_device_id(dev)))
            else:
                dev.close()
        except PermissionError:
            permission_errors += 1
        except OSError:
            if dev is not None:
                try:
                    dev.close()
                except OSError:
                    pass

    # Fallback check: if evdev.list_devices() missed nodes due to permissions on
    # /dev/input/event*, count unreadable event nodes directly for clear diagnostics.
    if permission_errors == 0 and not found:
        try:
            for entry in os.listdir("/dev/input"):
                if not entry.startswith("event"):
                    continue
                full_path = os.path.join("/dev/input", entry)
                if not os.access(full_path, os.R_OK):
                    permission_errors += 1
        except OSError:
            pass

    return found, permission_errors


def _print_linux_permission_help(perm_errors: int) -> None:
    print(
        "\n[FEHLER / PERMISSION DENIED] Keine lesbaren Maus-Geräte unter /dev/input/event* gefunden.",
        file=sys.stderr,
    )
    if perm_errors > 0:
        print(
            f"Es wurden {perm_errors} Eingabegerät(e) aufgrund fehlender Leserechte übersprungen.",
            file=sys.stderr,
        )
    print(
        "\nSo gibst du deinem Benutzer dauerhaft Zugriff (empfohlen):\n"
        "  sudo usermod -aG input $USER\n"
        "  # Danach ab- und wieder anmelden (oder Rechner neu starten).\n\n"
        "Oder für einen schnellen Test sofort mit Root-Rechten starten:\n"
        "  sudo python3 tools/dual_mouse_bridge.py\n\n"
        "Alternativ kannst du im Spiel jederzeit den 1-Maus-Testmodus nutzen.\n",
        file=sys.stderr,
    )


def _run_linux(args: argparse.Namespace) -> int:
    try:
        import evdev
        from evdev import ecodes
    except ImportError:
        print(
            "Fehler: Das Python-Paket 'evdev' ist nicht installiert.\n"
            "Installiere es z. B. mit: pip install evdev (oder Systempaket python-evdev).",
            file=sys.stderr,
        )
        return 1

    if args.list:
        mice, perm_errors = _linux_scan_mice()
        if not mice:
            print("Keine lesbaren Mäuse gefunden.")
            if perm_errors > 0:
                _print_linux_permission_help(perm_errors)
                return 1
            return 0
        print(f"Gefundene Mäuse ({len(mice)}):")
        for dev, dev_id in mice:
            print(f"  - {dev.name} | path={dev.path} | id={dev_id}")
            dev.close()
        return 0

    sender = UdpSender(args.host, args.port, verbose=args.verbose)
    selector = selectors.DefaultSelector()
    tracked_by_path: Dict[str, LinuxMouseState] = {}
    running = True

    def stop_handler(_signum: int, _frame: object) -> None:
        nonlocal running
        running = False

    signal.signal(signal.SIGINT, stop_handler)
    signal.signal(signal.SIGTERM, stop_handler)

    btn_map = {
        ecodes.BTN_LEFT: "left",
        ecodes.BTN_RIGHT: "right",
        ecodes.BTN_MIDDLE: "middle",
    }

    def sync_devices(initial: bool = False) -> bool:
        scanned, perm_errors = _linux_scan_mice()
        scanned_paths = {dev.path for dev, _ in scanned}

        # Close removed devices
        for old_path in list(tracked_by_path.keys()):
            if old_path not in scanned_paths:
                state = tracked_by_path.pop(old_path)
                try:
                    selector.unregister(state.device.fileno())
                except (KeyError, ValueError, OSError):
                    pass
                try:
                    state.device.close()
                except OSError:
                    pass
                print(f"[Bridge] Gerät getrennt: {state.name} ({state.device_id})")

        # Register newly found devices
        for dev, dev_id in scanned:
            if dev.path in tracked_by_path:
                dev.close()
                continue
            try:
                os.set_blocking(dev.fileno(), False)
                state = LinuxMouseState(
                    device=dev,
                    device_id=dev_id,
                    name=dev.name,
                    path=dev.path,
                )
                selector.register(dev.fileno(), selectors.EVENT_READ, data=state)
                tracked_by_path[dev.path] = state
                print(f"[Bridge] Maus aktiv: {state.name} ({state.device_id})")
            except OSError as exc:
                print(f"[Bridge] Konnte {dev.path} nicht öffnen: {exc}", file=sys.stderr)
                try:
                    dev.close()
                except OSError:
                    pass

        if initial and not tracked_by_path:
            if perm_errors > 0 and not args.wait:
                _print_linux_permission_help(perm_errors)
                return False
            if perm_errors > 0:
                _print_linux_permission_help(perm_errors)
            else:
                print("[Bridge] Noch keine Maus gefunden – warte auf Geräte (--wait)...")
        return True

    print(f"[Bridge] Starte Linux evdev UDP-Bridge -> {args.host}:{args.port}")
    if not sync_devices(initial=True):
        sender.close()
        selector.close()
        return 1

    last_hb = 0.0
    last_scan = time.monotonic()

    try:
        while running:
            now = time.monotonic()
            if now - last_hb >= HEARTBEAT_INTERVAL_SEC:
                devices_payload = [
                    {"id": st.device_id, "name": st.name}
                    for st in tracked_by_path.values()
                ]
                sender.send_heartbeat(devices_payload)
                last_hb = now

            if now - last_scan >= RESCAN_INTERVAL_SEC:
                sync_devices(initial=False)
                last_scan = now

            events = selector.select(timeout=0.2)
            for key, _mask in events:
                state: LinuxMouseState = key.data
                disconnected = False
                try:
                    for ev in state.device.read():
                        if ev.type == ecodes.EV_REL:
                            if ev.code == ecodes.REL_X:
                                state.dx += ev.value
                            elif ev.code == ecodes.REL_Y:
                                state.dy += ev.value
                        elif ev.type == ecodes.EV_KEY:
                            btn_name = btn_map.get(ev.code)
                            if btn_name is not None and ev.value in (0, 1):
                                sender.send(
                                    {
                                        "t": "b",
                                        "id": state.device_id,
                                        "btn": btn_name,
                                        "down": ev.value == 1,
                                    }
                                )
                        elif ev.type == ecodes.EV_SYN:
                            if ev.code == ecodes.SYN_REPORT:
                                if state.dx != 0 or state.dy != 0:
                                    sender.send(
                                        {
                                            "t": "m",
                                            "id": state.device_id,
                                            "dx": state.dx,
                                            "dy": state.dy,
                                        }
                                    )
                                    state.dx = 0
                                    state.dy = 0
                            elif ev.code == getattr(ecodes, "SYN_DROPPED", 3):
                                state.dx = 0
                                state.dy = 0
                except BlockingIOError:
                    pass
                except OSError:
                    disconnected = True

                if disconnected:
                    tracked_by_path.pop(state.path, None)
                    try:
                        selector.unregister(key.fileobj)
                    except (KeyError, ValueError, OSError):
                        pass
                    try:
                        state.device.close()
                    except OSError:
                        pass
                    print(f"[Bridge] Gerät entfernt: {state.name} ({state.device_id})")
    finally:
        for state in list(tracked_by_path.values()):
            try:
                selector.unregister(state.device.fileno())
            except (KeyError, ValueError, OSError):
                pass
            try:
                state.device.close()
            except OSError:
                pass
        selector.close()
        sender.close()
        print("[Bridge] Beendet.")

    return 0


# ---------------------------------------------------------------------------
# Windows backend (Win32 WM_INPUT Raw Input via ctypes)
# ---------------------------------------------------------------------------


def _run_windows(args: argparse.Namespace) -> int:
    import ctypes
    from ctypes import wintypes

    user32 = ctypes.windll.user32
    kernel32 = ctypes.windll.kernel32

    WM_INPUT = 0x00FF
    WM_DESTROY = 0x0002
    HWND_MESSAGE = wintypes.HWND(-3)

    RIDEV_INPUTSINK = 0x00000100
    RID_INPUT = 0x10000003
    RIDI_DEVICENAME = 0x20000007
    RIM_TYPEMOUSE = 0

    MOUSE_MOVE_ABSOLUTE = 0x01
    RI_MOUSE_LEFT_BUTTON_DOWN = 0x0001
    RI_MOUSE_LEFT_BUTTON_UP = 0x0002
    RI_MOUSE_RIGHT_BUTTON_DOWN = 0x0004
    RI_MOUSE_RIGHT_BUTTON_UP = 0x0008
    RI_MOUSE_MIDDLE_BUTTON_DOWN = 0x0010
    RI_MOUSE_MIDDLE_BUTTON_UP = 0x0020

    LRESULT = ctypes.c_ssize_t
    WNDPROC = ctypes.WINFUNCTYPE(
        LRESULT, wintypes.HWND, wintypes.UINT, wintypes.WPARAM, wintypes.LPARAM
    )

    class WNDCLASSEXW(ctypes.Structure):
        _fields_ = [
            ("cbSize", wintypes.UINT),
            ("style", wintypes.UINT),
            ("lpfnWndProc", WNDPROC),
            ("cbClsExtra", ctypes.c_int),
            ("cbWndExtra", ctypes.c_int),
            ("hInstance", wintypes.HINSTANCE),
            ("hIcon", wintypes.HICON),
            ("hCursor", wintypes.HANDLE),
            ("hbrBackground", wintypes.HBRUSH),
            ("lpszMenuName", wintypes.LPCWSTR),
            ("lpszClassName", wintypes.LPCWSTR),
            ("hIconSm", wintypes.HICON),
        ]

    class RAWINPUTDEVICE(ctypes.Structure):
        _fields_ = [
            ("usUsagePage", wintypes.USHORT),
            ("usUsage", wintypes.USHORT),
            ("dwFlags", wintypes.DWORD),
            ("hwndTarget", wintypes.HWND),
        ]

    class RAWINPUTDEVICELIST(ctypes.Structure):
        _fields_ = [
            ("hDevice", wintypes.HANDLE),
            ("dwType", wintypes.DWORD),
        ]

    class RAWINPUTHEADER(ctypes.Structure):
        _fields_ = [
            ("dwType", wintypes.DWORD),
            ("dwSize", wintypes.DWORD),
            ("hDevice", wintypes.HANDLE),
            ("wParam", wintypes.WPARAM),
        ]

    class RAWMOUSE_BUTTONS_STRUCT(ctypes.Structure):
        _fields_ = [
            ("usButtonFlags", wintypes.USHORT),
            ("usButtonData", wintypes.USHORT),
        ]

    class RAWMOUSE_BUTTONS_UNION(ctypes.Union):
        _fields_ = [
            ("ulButtons", wintypes.ULONG),
            ("s", RAWMOUSE_BUTTONS_STRUCT),
        ]

    class RAWMOUSE(ctypes.Structure):
        _fields_ = [
            ("usFlags", wintypes.USHORT),
            ("buttons", RAWMOUSE_BUTTONS_UNION),
            ("ulRawButtons", wintypes.ULONG),
            ("lLastX", wintypes.LONG),
            ("lLastY", wintypes.LONG),
            ("ulExtraInformation", wintypes.ULONG),
        ]

    class RAWINPUT_DATA_UNION(ctypes.Union):
        _fields_ = [("mouse", RAWMOUSE)]

    class RAWINPUT(ctypes.Structure):
        _fields_ = [
            ("header", RAWINPUTHEADER),
            ("data", RAWINPUT_DATA_UNION),
        ]

    user32.DefWindowProcW.argtypes = [
        wintypes.HWND,
        wintypes.UINT,
        wintypes.WPARAM,
        wintypes.LPARAM,
    ]
    user32.DefWindowProcW.restype = LRESULT

    def get_device_identity(h_device: int) -> Tuple[str, str]:
        if not h_device:
            return ("winraw:virtual", "Virtual Mouse")
        size = wintypes.UINT(0)
        user32.GetRawInputDeviceInfoW(
            wintypes.HANDLE(h_device), RIDI_DEVICENAME, None, ctypes.byref(size)
        )
        if size.value > 0:
            buf = ctypes.create_unicode_buffer(size.value)
            copied = user32.GetRawInputDeviceInfoW(
                wintypes.HANDLE(h_device), RIDI_DEVICENAME, buf, ctypes.byref(size)
            )
            if copied > 0 and buf.value:
                raw_name = buf.value
                short_name = raw_name.split("#")[1] if "#" in raw_name else raw_name
                return (f"winraw:{raw_name}", f"Mouse ({short_name})")
        return (f"winraw:{h_device}", f"Mouse #{h_device}")

    def enumerate_mice() -> List[dict]:
        count = wintypes.UINT(0)
        cb_size = ctypes.sizeof(RAWINPUTDEVICELIST)
        user32.GetRawInputDeviceList(None, ctypes.byref(count), cb_size)
        if count.value == 0:
            return []
        arr = (RAWINPUTDEVICELIST * count.value)()
        copied = user32.GetRawInputDeviceList(arr, ctypes.byref(count), cb_size)
        mice = []
        for i in range(max(0, copied)):
            if arr[i].dwType == RIM_TYPEMOUSE:
                dev_id, dev_name = get_device_identity(arr[i].hDevice)
                mice.append({"id": dev_id, "name": dev_name})
        return mice

    if args.list:
        mice = enumerate_mice()
        print(f"Gefundene Mäuse ({len(mice)}):")
        for m in mice:
            print(f"  - {m['name']} | id={m['id']}")
        return 0

    sender = UdpSender(args.host, args.port, verbose=args.verbose)
    known_devices: Dict[int, Tuple[str, str]] = {}
    devices_lock = threading.Lock()
    stop_event = threading.Event()

    def heartbeat_loop() -> None:
        while not stop_event.is_set():
            with devices_lock:
                if known_devices:
                    payload = [
                        {"id": dev_id, "name": dev_name}
                        for dev_id, dev_name in known_devices.values()
                    ]
                else:
                    payload = enumerate_mice()
            sender.send_heartbeat(payload)
            stop_event.wait(HEARTBEAT_INTERVAL_SEC)

    button_checks = (
        (RI_MOUSE_LEFT_BUTTON_DOWN, "left", True),
        (RI_MOUSE_LEFT_BUTTON_UP, "left", False),
        (RI_MOUSE_RIGHT_BUTTON_DOWN, "right", True),
        (RI_MOUSE_RIGHT_BUTTON_UP, "right", False),
        (RI_MOUSE_MIDDLE_BUTTON_DOWN, "middle", True),
        (RI_MOUSE_MIDDLE_BUTTON_UP, "middle", False),
    )

    def wnd_proc(hwnd: int, msg: int, wparam: int, lparam: int) -> int:
        if msg == WM_INPUT:
            dw_size = wintypes.UINT(0)
            hdr_size = ctypes.sizeof(RAWINPUTHEADER)
            user32.GetRawInputData(
                wintypes.HANDLE(lparam), RID_INPUT, None, ctypes.byref(dw_size), hdr_size
            )
            if dw_size.value > 0:
                buf = ctypes.create_string_buffer(dw_size.value)
                read_bytes = user32.GetRawInputData(
                    wintypes.HANDLE(lparam),
                    RID_INPUT,
                    buf,
                    ctypes.byref(dw_size),
                    hdr_size,
                )
                if read_bytes > 0:
                    raw = ctypes.cast(buf, ctypes.POINTER(RAWINPUT)).contents
                    if raw.header.dwType == RIM_TYPEMOUSE:
                        h_dev = raw.header.hDevice or 0
                        with devices_lock:
                            if h_dev not in known_devices:
                                known_devices[h_dev] = get_device_identity(h_dev)
                            dev_id, _ = known_devices[h_dev]

                        mouse = raw.data.mouse
                        if (mouse.usFlags & MOUSE_MOVE_ABSOLUTE) == 0 and (
                            mouse.lLastX != 0 or mouse.lLastY != 0
                        ):
                            sender.send(
                                {
                                    "t": "m",
                                    "id": dev_id,
                                    "dx": int(mouse.lLastX),
                                    "dy": int(mouse.lLastY),
                                }
                            )
                        flags = mouse.buttons.s.usButtonFlags
                        if flags:
                            for mask, btn_name, is_down in button_checks:
                                if flags & mask:
                                    sender.send(
                                        {
                                            "t": "b",
                                            "id": dev_id,
                                            "btn": btn_name,
                                            "down": is_down,
                                        }
                                    )
            return 0
        if msg == WM_DESTROY:
            user32.PostQuitMessage(0)
            return 0
        return user32.DefWindowProcW(hwnd, msg, wparam, lparam)

    wnd_proc_cb = WNDPROC(wnd_proc)
    h_inst = kernel32.GetModuleHandleW(None)
    class_name = "TwoMiceRawInputBridgeWindow"

    wc = WNDCLASSEXW()
    wc.cbSize = ctypes.sizeof(WNDCLASSEXW)
    wc.lpfnWndProc = wnd_proc_cb
    wc.hInstance = h_inst
    wc.lpszClassName = class_name
    user32.RegisterClassExW(ctypes.byref(wc))

    hwnd = user32.CreateWindowExW(
        0, class_name, "TwoMiceBridge", 0, 0, 0, 0, 0, HWND_MESSAGE, None, h_inst, None
    )
    if not hwnd:
        print("[Bridge] Konnte Raw-Input-Fenster nicht erstellen.", file=sys.stderr)
        sender.close()
        return 1

    rid = RAWINPUTDEVICE(0x01, 0x02, RIDEV_INPUTSINK, hwnd)
    if not user32.RegisterRawInputDevices(
        ctypes.byref(rid), 1, ctypes.sizeof(RAWINPUTDEVICE)
    ):
        print("[Bridge] RegisterRawInputDevices fehlgeschlagen.", file=sys.stderr)
        user32.DestroyWindow(hwnd)
        sender.close()
        return 1

    print(f"[Bridge] Starte Windows Raw-Input UDP-Bridge -> {args.host}:{args.port}")
    hb_thread = threading.Thread(target=heartbeat_loop, daemon=True)
    hb_thread.start()

    msg = wintypes.MSG()
    try:
        while user32.GetMessageW(ctypes.byref(msg), None, 0, 0) > 0:
            user32.TranslateMessage(ctypes.byref(msg))
            user32.DispatchMessageW(ctypes.byref(msg))
    except KeyboardInterrupt:
        pass
    finally:
        stop_event.set()
        user32.DestroyWindow(hwnd)
        sender.close()
        print("[Bridge] Beendet.")
    return 0


def parse_args(argv: Optional[List[str]] = None) -> argparse.Namespace:
    parser = argparse.ArgumentParser(
        description="Streamt getrennte Raw-Input-Events mehrerer Mäuse per UDP an Godot."
    )
    parser.add_argument(
        "--host",
        default=DEFAULT_HOST,
        help=f"Ziel-Host (Standard: {DEFAULT_HOST})",
    )
    parser.add_argument(
        "--port",
        type=int,
        default=DEFAULT_PORT,
        help=f"Ziel-UDP-Port (Standard: {DEFAULT_PORT})",
    )
    parser.add_argument(
        "--list",
        action="store_true",
        help="Erkannte Mäuse inkl. Geräte-IDs auflisten und beenden.",
    )
    parser.add_argument(
        "--verbose",
        action="store_true",
        help="Gesendete Bewegungs- und Klick-Pakete im Terminal ausgeben.",
    )
    parser.add_argument(
        "--wait",
        action="store_true",
        help="Unter Linux weiter warten, auch wenn anfangs noch keine Maus lesbar ist.",
    )
    return parser.parse_args(argv)


def main(argv: Optional[List[str]] = None) -> int:
    args = parse_args(argv)
    if sys.platform.startswith("linux"):
        return _run_linux(args)
    if sys.platform == "win32":
        return _run_windows(args)
    print(
        f"Nicht unterstütztes Betriebssystem '{sys.platform}'. "
        "Unterstützt werden Linux (evdev) und Windows (Win32 Raw Input).",
        file=sys.stderr,
    )
    return 1


if __name__ == "__main__":
    raise SystemExit(main())
