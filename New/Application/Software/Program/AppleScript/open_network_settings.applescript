-- ============================================================================
-- Toho-Studio v3.0.0 — macOS Network Settings Quick Opener
-- Used for VirtualBuddy NAT / NanndemoyaCloud connectivity diagnostics
-- ============================================================================

on run
    try
        do shell script "open 'x-apple.systempreferences:com.apple.Network-Settings.extension'"
    on error
        tell application "System Settings"
            activate
        end tell
    end try
    return "OPENED_NETWORK_SETTINGS"
end run
