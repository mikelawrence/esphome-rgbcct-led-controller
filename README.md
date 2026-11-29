# ESPHome RGBCCT LED Controller

<p align="center">
  <a href="pcb/README.md"><img src="pcb-expansion-rev-a/meta/esphome-rgbcct-led-controller-with-expansion.png" width="60%"></a>
</p>

This project evolved from the need to support LED strips for growing African Violets. It is surprising how much light plants need and how little light LED strip actually put out. My original approach was three strips composed of Cool White (CW) and Warm White LEDs (WW). But it wasn't until I purchased a Photosynthetically Active Radiation (PAR) meter to measure the Photosynthetic Photon Flux Density (PPFD, units µmol/m²/s) just how un-bright my setup was. These units are interesting. The first part, µmol, is a number, specifically one-millionth of a mole, or 6.022 x 10²³ / 1,000,000 or 6.022 x 10¹⁷. The second part is an area, 1 meter squared. And finally time in seconds. When put together it is basically the number of photons striking a one meter squared area per second. Most measurements of light intensity, like lux, lumens, or luminance, are based on human perception are not really good for plants so PAR/PPFD was developed in the 1970s by Dr. Keith McCree. When I measured the light output of my setup with my shiny new PAR meter I got 20PPFD with my original setup of three strips of CW and WW LEDs between 60 and 200PPFD. There is different and sometimes conflicting information on the Internet but the range I found for African Violets is somewhere between 60 and 200PPFD. So my setup was three times less than minimum of 60PPFD.

Clearly I need more light. I started looking on Internet for "brighter" LED strips. I found [these](https://www.superlightingled.com/dc24v-112ledsm-highest-density-5in1-rgbww-led-strip-smd5050-164ft-p-5599.html) from SUPERLIGHTINGLED they have 5 different LEDS, Red, Green, Blue, Warm White and Cool Light. This is five PWM channels which reduces the available controllers to only a few but I did find a Zigbee 5-channel controller. But the control of the LEDs are difficult. What I really needed was to turn on all LEDS simultaneously and this controller could not so this with Home Assistant. It also adjust the light intensity with gamma which again is based on human perception. I found another controller from GLEDOPTO with WLED installed which gave me chance to control everything in the way I wanted and that is when I realized turning all the LEDS on at the same time caused them to warm up to more than 50°C. Not necessarily a problem but one that would probably shorten the life of the strips. I ended up with five of these LED strips per shelf running at a reduced intensity and still have 80PPFD.

Now that the light levels are in better range I decided to design my own LED controller because I wanted to add 4-Pin computer fan control and temperature measurement of both ambient and some of the LED strips to make sure I wasn't getting them too hot.

This LED controller supports the following:

* ESP32-S3
* ESPHome software development
* USB-C Interface for initial/ongoing programming, OTA will still be the primary mean of programming
* Power, Voltage and Current measurement with an INA232
* 5-Channel PWM LED control
* Supporting 5-24V Vin, this same voltage is applied to the LED and fan
* Two configurations: One supporting 5A and with the addition of two transistors 10A total current
* Each channel comfortably supports 2A simultaneous and up to 3-4A singly
* Vin is well protected
  * No damage input range is ±33V, TVS will adsorb higher transients
  * Over current shutdown
  * Over temperature shutdown
  * Short circuit shutdown
  * Reverse Polarity shutdown
  * Over Voltage Lockout
  * Under Voltage Lockout
* PCB temperature measurement near the Vin protection circuit. This is broken.
* Each channel is a protected MOSFET, if will shutdown when over temperature and will take a short to ground without damage
* With the addition of an expansion board
  * LED strip temperature measurement with 10K thermistors.
  * Ambient temperature measurement with a commonly available SHTXX I²C sensor

## Main PCB

<p align="center">
  <a href="pcb/README.md"><img src="pcb/meta/esphome-rgbcct-led-controller-top-view.png" width="60%"></a>
</p>

View the [README](pcb/README.md) for more information about this PCB.

## Temperature Expansion PCBs

<p align="center">
    <a href="pcb-expansion-rev-a/README.md"><img src="pcb-expansion-rev-a/meta/esphome-rgbcct-led-controller-expansion-front-view.png" width="48%"></a>
    <a href="pcb-expansion-rev-b/README.md"><img src="pcb-expansion-rev-b/meta/esphome-rgbcct-led-controller-expansion-front-view.png" width="48%"></a>
</p>

View the [Rev A README](pcb-expansion-rev-a/README.md) or [Rev B README](pcb-expansion-rev-b/README.md) for more information.

## Configuration

[RGBCCT LED Controller GH Pages](https://mikelawrence.github.io/esphome-rgbcct-led-controller/) provides installation and Home Assistant configuration support.

The regular configurations track the external components' `main` branches.
The factory configurations override these references with release commit
SHAs, which Renovate updates along with their version comments when new
component tags are published. The substitutions can also be overridden if
needed. GitHub Actions updates remain managed by Dependabot.

## Local builds

With Docker Desktop running and PowerShell 7 (`pwsh.exe`) installed, use the
**ML ESPHome: Build ESPHome test configs** VS Code task. It first runs
**ML ESPHome: Validate ESPHome component**, which checks all repository YAML
with the same strict yamllint rules as CI. This configuration repository has
no component C++, Python, or component-convention checks to run.

The build compiles the normal and factory configurations for both controllers
with the stable and dev ESPHome images. Each configuration's result is reported
separately.
Validation and build progress appear in live, color-coded tables in an
interactive terminal; redirected output contains the final table only.
Set `NO_COLOR` to disable colors. Build phases, warning and error counts,
and per-configuration results and diagnostic counts are shown in the table;
full output is saved to the logs while the builds run.
Only the latest validation log and one latest log for each selected build
and configuration are retained under `.esphome/`. Log names include the ESPHome
version, reduced configuration name, and run date,
for example `build-stable-5amp-2026-11-29.log`,
`build-dev-5amp-factory-2026-11-29.log`, and `validate-2026-11-29.log`.
Images are downloaded if missing; separate
Docker volumes retain each version's build and download caches. The
**ML ESPHome: Clear cached downloads** task removes this project's cache
volumes, but does not remove shared Docker images.

The same build can be run from PowerShell:

```powershell
.\.devcontainer\validate.ps1
.\.devcontainer\build.ps1 -Version stable -Controller all
```

Omit either build parameter to build all versions or both controllers
respectively. Running the build script directly does not run validation first.
Local builds use the external component sources specified in the YAML files.

## Web Server

Th Web Server is enabled in the current configuration. The default username is `light` and password is `password`. Auth is enabled mainly because manual firmware updates are enabled in the Web Server.
