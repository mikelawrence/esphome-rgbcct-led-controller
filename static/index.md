![Sensor](https://raw.githubusercontent.com/mikelawrence/esphome-rgbcct-led-controller/main/pcb/meta/esphome-rgbcct-led-controller-top-view.png)

# Web Installation

Use the button below to install pre-built firmware directly to your hardware via USB. You must use Google Chrome or Microsoft Edge to program your device. Firefox does not work.

> This will install version <span id="current-version">loading...</span>.

<script>
async function loadVersion() {
    try {
    // 1. Fetch the JSON file (use a relative path or full URL)
    const response = await fetch('firmware/rgbcct-led-ctrl-5amp.manifest.json');
    if (!response.ok) {
        throw new Error(`HTTP error! status: ${response.status}`);
    }

    // 2. Parse the JSON data
    const data = await response.json();

    // 3. Extract the 'version' property and display it
    document.getElementById('current-version').textContent = data.version;
    } catch (error) {
    console.error('Failed to load version:', error);
    document.getElementById('current-version').textContent = 'Unavailable';
    }
}

loadVersion();
</script>

| &nbsp; &nbsp; &nbsp; &nbsp; &nbsp; 5A Nominal 10A Short &nbsp; &nbsp; &nbsp; &nbsp; &nbsp; | &nbsp; &nbsp; &nbsp; &nbsp; &nbsp; 10A Nominal 20A Short &nbsp; &nbsp; &nbsp; &nbsp; &nbsp; |
| :---: | :---: |
| <esp-web-install-button manifest="firmware/rgbcct-led-ctrl-5amp.manifest.json"></esp-web-install-button> | <esp-web-install-button manifest="firmware/rgbcct-led-ctrl-10amp.manifest.json"></esp-web-install-button> |

<script type="module" src="https://unpkg.com/esp-web-tools@10/dist/web/install-button.js?module"></script>

# Configuration Notes

Click [Home Assistant configuration page](./home-assistant.html) to learn what's available in Home Assistant.
