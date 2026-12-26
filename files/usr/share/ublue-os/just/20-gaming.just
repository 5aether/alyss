# Install Content Manager and Custom Shaders Patch 0.3.1 for Assetto Corsa. Steam and Assetto Corsa must be installed.
[group("gaming")]
setup-content-manager:
    #!/usr/bin/bash
    exec /usr/libexec/alyss/setup-content-manager.sh

# Install No Hesi Launcher, WebView2 and the fixes for Assetto Corsa. Steam and Assetto Corsa must be installed.
[group("gaming")]
setup-no-hesi:
    #!/usr/bin/bash
    exec /usr/libexec/alyss/setup-no-hesi.sh

# Set up a USB handbrake as a joystick named Handbrake. It asks you to choose the device from the USB list.
[group("gaming")]
[positional-arguments]
setup-handbrake DEVICE="":
    #!/usr/bin/bash
    exec /usr/libexec/alyss/setup-handbrake.sh "$@"

# Install Deadband for supported controllers and mice, and add its device access rules.
[group("gaming")]
setup-deadband:
    #!/usr/bin/bash
    exec /usr/libexec/alyss/setup-deadband.sh
