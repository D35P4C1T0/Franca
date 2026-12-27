# Build Franca on Arch Linux

Use a C and C++ toolchain, Make, pkg-config, Rust with Cargo, Qt 6 development tools including Qt Declarative, and KDE Kirigami. Plasma Integration supplies the Qt platform theme on KDE Plasma. Install Python and the PyQt6 or PyQt5 build tools for the plugin editors included by `make install`.

For native JSFX editors, install the FreeType, Fontconfig, OpenGL and X11 development files before building. Run `make features` to check which drivers, plugin formats, and editors will be available. For full Linux hosting support, build with liblo, libmagic, FluidSynth, libsndfile, ALSA, PulseAudio, and the X11 and OpenGL libraries.

From the `main` source directory, build and launch the desktop app.

```sh
make
./bin/franca-ui
```

Use `make -j"$(nproc)"` for a parallel build and `make check-franca` for a smoke test. For an existing PipeWire setup, use the JACK driver and the same engine mode as your Carla setup. Run `pw-jack ./bin/franca-ui project.carxp` when you need to select PipeWire’s JACK implementation explicitly. Open the Patchbay to connect the rack to your existing virtual mic.

## Wine

To build the 64-bit Windows plugin scanner and bridge alongside the Linux build, use the MinGW-w64 toolchain and Wine with `winegcc` available.

```sh
make -j"$(nproc)" win64 CC=x86_64-w64-mingw32-gcc CXX=x86_64-w64-mingw32-g++ AR=x86_64-w64-mingw32-ar
make wine64
```

Keep your existing Wine prefix and plugin paths in Preferences. For a fresh configuration, enable experimental features, plugin bridges, and Wine bridges in Preferences, then refresh the plugin list. The paired `win32` and `wine32` recipes require a Wine toolchain with 32-bit Unix development libraries.

## Install

After building, run `make install` with a writable `PREFIX`, or use the privileges required by your chosen prefix. Franca installs its launcher, desktop entry, private runtime files, and the `franca.lv2` plugin bundle into `$PREFIX/lib/lv2/franca.lv2`. `DESTDIR` is available for staging packages.

```sh
make install PREFIX="$HOME/.local"
"$HOME/.local/bin/franca"
```

To build only the LV2 plugin bundle, run `make lv2` (output in `bin/franca.lv2`).

## Flatpak

Download the `.flatpak` file from [GitHub Releases](https://github.com/D35P4C1T0/Franca/releases) and install it with Flatpak. The bundle uses the KDE 6.10 runtime.

```sh
flatpak install --user './Franca-<version>-x86_64.flatpak'
flatpak run io.github.d35p4c1t0.Franca
```

Use the native build for Wine-bridged plugins. The Flatpak runs inside its own Linux sandbox.
