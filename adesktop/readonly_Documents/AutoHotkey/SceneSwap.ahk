#Requires AutoHotkey v2.0
#SingleInstance Force

; Ctrl + Alt + S swaps windows between monitor 1 and monitor 2.
^!s::SwapMonitorContents(1, 2)

SwapMonitorContents(monA := 1, monB := 2) {
    if MonitorGetCount() < 2 {
        MsgBox "Need at least two monitors."
        return
    }

    a := GetMonitorRect(monA)
    b := GetMonitorRect(monB)

    windows := []

    ; Collect windows first so moving one window does not affect enumeration.
    for hwnd in WinGetList() {
        if !IsNormalWindow(hwnd)
            continue

        try {
            WinGetPos &x, &y, &w, &h, "ahk_id " hwnd
        } catch {
            continue
        }

        if (w <= 0 || h <= 0)
            continue

        srcMon := GetWindowMonitor(x, y, w, h, a, b)

        if (srcMon = 0)
            continue

        maxState := WinGetMinMax("ahk_id " hwnd)

        windows.Push({
            hwnd: hwnd,
            x: x,
            y: y,
            w: w,
            h: h,
            src: srcMon,
            maximized: maxState = 1
        })
    }

    ; Move windows.
    for item in windows {
        src := item.src = monA ? a : b
        dst := item.src = monA ? b : a

        ; Windows 11 behaves better if maximized windows are restored before moving.
        if item.maximized {
            try WinRestore "ahk_id " item.hwnd
            Sleep 40
        }

        nx := dst.left + Round((item.x - src.left) * dst.width / src.width)
        ny := dst.top  + Round((item.y - src.top)  * dst.height / src.height)
        nw := Round(item.w * dst.width / src.width)
        nh := Round(item.h * dst.height / src.height)

        try {
            WinMove nx, ny, nw, nh, "ahk_id " item.hwnd
        }

        if item.maximized {
            Sleep 40
            try WinMaximize "ahk_id " item.hwnd
        }
    }
}

GetMonitorRect(n) {
    MonitorGet n, &left, &top, &right, &bottom

    return {
        left: left,
        top: top,
        right: right,
        bottom: bottom,
        width: right - left,
        height: bottom - top
    }
}

GetWindowMonitor(x, y, w, h, monA, monB) {
    areaA := IntersectionArea(x, y, w, h, monA)
    areaB := IntersectionArea(x, y, w, h, monB)

    if (areaA = 0 && areaB = 0)
        return 0

    return areaA >= areaB ? 1 : 2
}

IntersectionArea(x, y, w, h, mon) {
    left   := Max(x, mon.left)
    top    := Max(y, mon.top)
    right  := Min(x + w, mon.right)
    bottom := Min(y + h, mon.bottom)

    if (right <= left || bottom <= top)
        return 0

    return (right - left) * (bottom - top)
}

IsNormalWindow(hwnd) {
    try {
        title := WinGetTitle("ahk_id " hwnd)
        class := WinGetClass("ahk_id " hwnd)
        style := WinGetStyle("ahk_id " hwnd)
        exStyle := WinGetExStyle("ahk_id " hwnd)
    } catch {
        return false
    }

    ; Skip untitled/system windows.
    if title = ""
        return false

    ; Skip desktop/taskbar/shell surfaces.
    if class ~= "^(Progman|WorkerW|Shell_TrayWnd|Shell_SecondaryTrayWnd|Button)$"
        return false

    ; Must be visible.
    if !(style & 0x10000000) ; WS_VISIBLE
        return false

    ; Skip child/tool windows.
    if (style & 0x40000000) ; WS_CHILD
        return false

    if (exStyle & 0x00000080) ; WS_EX_TOOLWINDOW
        return false

    return true
}