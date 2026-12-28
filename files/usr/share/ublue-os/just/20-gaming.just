alias setup-content-manager := setup-contentmanager
alias setup-no-hesi := setup-nohesi

# Install Content Manager, Custom Shaders Patch 0.3.1 and .NET Framework 4.8 for Assetto Corsa. It works alone or together with setup-nohesi. Steam and Assetto Corsa must be installed.
[group("gaming")]
setup-contentmanager:
    #!/usr/bin/bash
    exec /usr/libexec/alyss/setup-content-manager.sh

# Install No Hesi Launcher, WebView2 and the fixes for Assetto Corsa. It works alone or together with setup-contentmanager. Steam and Assetto Corsa must be installed.
[group("gaming")]
setup-nohesi:
    #!/usr/bin/bash
    exec /usr/libexec/alyss/setup-no-hesi.sh

# Install the latest GE-Proton release from GitHub into Steam.
[group("gaming")]
install-proton-ge:
    #!/usr/bin/bash
    exec /usr/libexec/alyss/install-proton-ge.sh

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
