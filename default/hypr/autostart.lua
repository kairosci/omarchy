local runtime = os.getenv("XDG_RUNTIME_DIR")
local signature = os.getenv("HYPRLAND_INSTANCE_SIGNATURE")
local started = false
local marker = runtime and signature and runtime .. "/hypr/" .. signature .. "/omarchy-autostart"

local function start_once()
  if marker then
    local existing = io.open(marker, "r")
    if existing then
      existing:close()
      return
    end

    -- Hyprland starts a fresh Lua state on every reload. This marker keeps a
    -- config.reloaded callback from repeating session services and post-boot
    -- hooks, while a restarted compositor gets a new instance directory.
    local file = io.open(marker, "w")
    if not file then
      return
    end
    file:write("started\n")
    file:close()
  elseif started then
    return
  end

  started = true

  -- Slow app launch fix -- set systemd and D-Bus activation vars before
  -- starting session services.
  hl.exec_cmd("dbus-update-activation-environment --systemd --all")

  hl.exec_cmd("omarchy-launch-shell")
  hl.exec_cmd("omarchy-provision-first-run")
  -- The hidden browser keeps the environment it starts with all session, and a
  -- queued command may need the browser closed, so it starts after both and
  -- out of the way of the first frame.
  hl.exec_cmd("dbus-update-activation-environment --systemd --all; omarchy-provision-next-boot; sleep 2; systemctl --user start omarchy-browser-prewarm.service")
  hl.exec_cmd("omarchy-powerprofiles-init")
  hl.exec_cmd("omarchy-hyprland-software-rendering")
  hl.exec_cmd(o.launch("omarchy-hyprland-monitor-watch"))

  -- Defer background daemons that aren't needed for the first frame so
  -- omarchy-shell brings up the desktop without competing for CPU and I/O.
  -- Encrypted drives unlock with their keyfile or ask for their password in the shell (omarchy-drive-unlock).
  hl.exec_cmd("sleep 2 && " .. o.launch("omarchy-drive-automount"))

  -- Run post-boot hooks after startup config has loaded.
  hl.exec_cmd("sleep 2 && omarchy-hook post-boot")
end

hl.on("hyprland.start", start_once)

-- Hyprland's safe-mode dialog can load the user config after hyprland.start
-- already fired. Run the same session startup then, guarded by the instance
-- marker above so ordinary config reloads do not repeat it.
hl.on("config.reloaded", start_once)
