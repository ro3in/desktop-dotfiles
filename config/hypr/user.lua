-- Your own Hyprland settings. DarkShadow's Shell never changes this file (updates leave it alone).
-- It is loaded last, so whatever you set here wins over the shell's config. Put your changes here instead of
-- hyprland.lua (an update brings a new hyprland.lua; your old one is in ~/.config/darkshadows-shell-backup-*).
-- Docs: https://wiki.hypr.land
--
-- Examples:
-- hl.bind("SUPER + B", hl.dsp.exec_cmd("firefox"))
-- hl.config({ input = { repeat_delay = 300, repeat_rate = 40 } })
-- hl.config({ general = { gaps_in = 4, gaps_out = 8 } })
-- hl.on("hyprland.start", function() hl.exec_cmd("discord") end)

pcall(hl.unbind, "SUPER + G")
hl.bind("SUPER + G", hl.dsp.exec_cmd("gtk-launch chrome-gdfaincndogidkdcdkhapmbffkckdkhn-Default.desktop"))
hl.bind("SUPER + SHIFT + G", hl.dsp.exec_cmd(os.getenv("HOME") .. "/.local/bin/rice-gamebar"))
pcall(hl.unbind, "SUPER + B")
hl.bind("SUPER + B", hl.dsp.exec_cmd("/opt/google/chrome/google-chrome --ozone-platform=wayland --enable-features=AcceleratedVideoDecodeLinuxGL,AcceleratedVideoDecodeLinuxZeroCopyGL,VaapiOnNvidiaGPUs,VaapiIgnoreDriverChecks --disable-features=UseChromeOSDirectVideoDecoder"))
pcall(hl.unbind, "SUPER + H")
hl.bind("SUPER + H", hl.dsp.exec_cmd("helium-browser"))
pcall(hl.unbind, "CONTROL + SHIFT + Escape")
hl.bind("CONTROL + SHIFT + Escape", hl.dsp.exec_cmd("missioncenter"))

-- EasyEffects with the DPDFNet plugin on LADSPA_PATH (wrapper sets LADSPA_PATH,
-- HUSHMIC_MODEL_PATH and ORT_DYLIB_PATH; see ~/.local/bin/easyeffects-dpdfnet)
hl.on("hyprland.start", function() hl.exec_cmd(os.getenv("HOME") .. "/.local/bin/easyeffects-dpdfnet --gapplication-service") end)

-- No tab groups: Hyprland 0.57 turns group:auto_group on by default, so every new window joins
-- the focused group and windows become tabs on one page instead of tiling next to each other.
-- Grouping still works when you ask for it (SUPER + G is taken, so it is the group dispatchers).
hl.config({ group = { auto_group = false } })
