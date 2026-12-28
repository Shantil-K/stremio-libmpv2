# Stremio for Ubuntu 24.04 / 26.04 and Linux Mint 22 / 27 (libmpv2)

Stremio `.deb` packages that install on newer versions of Ubuntu and Linux Mint, **without `libmpv1`**. They are compiled from [Stremio's source](https://github.com/Stremio/stremio-shell) by GitHub Actions, and new versions are built automatically.

**[Download the latest version](../../releases/latest)** (Ubuntu 24.04 / 26.04, Mint 22 / 27)

**[Download the dev version](../../releases?q=prerelease%3Atrue)** (Ubuntu 26.04 and Mint 27 only): Stremio's newer app, which needs [far fewer extra packages](#dev-version-fewer-extra-packages-ubuntu-2604-mint-27). Pick the newest one in the list.

## Does this fix your problem?

Yes, if the official `stremio_4.4.168-1_amd64.deb` gives you errors like these:

```
stremio depends on libmpv1 (>= 0.30.0); however:
  Package libmpv1 is not installed.
```
```
Package 'libmpv1' has no installation candidate
```
```
stremio: error while loading shared libraries: libmpv.so.1: cannot open shared object file
```
```
stremio: error while loading shared libraries: libcrypto.so.1.1: cannot open shared object file
```

**Why it happens:** the official package was built for older systems. It needs `libmpv1` and OpenSSL 1.1, but newer releases only have `libmpv2` and OpenSSL 3. On Ubuntu 26.04 and Mint 27, `librubberband2` is gone too.

**What this does differently:** common workarounds edit the package's dependencies, link `libmpv.so.2` to `libmpv.so.1`, or install an old `libssl1.1`. Here, Stremio is compiled for the libraries your system already has, so you need none of that.

## Install

| Your system | File to download |
|---|---|
| Ubuntu 26.04, Linux Mint 27 | `stremio_..._ubuntu26.04_amd64.deb` |
| Ubuntu 24.04, Linux Mint 22 | `stremio_..._ubuntu24.04_amd64.deb` |

1. Download the file for your system from [Releases](../../releases/latest).
2. Open a terminal in the download folder and run the line for your system:

   ```bash
   sudo apt install ./stremio_*_ubuntu26.04_amd64.deb
   ```
   ```bash
   sudo apt install ./stremio_*_ubuntu24.04_amd64.deb
   ```
3. Open Stremio from the menu, or run `stremio`.

Use `apt install` rather than `dpkg -i`, so everything Stremio needs is installed with it. You need to be online, because the package also downloads Stremio's streaming server (see [below](#what-is-in-the-package)).

If you already tried the official package and `apt` complains about broken packages, remove it first with `sudo apt remove stremio`. Your Stremio login and settings are kept.

**To update**, install the newer file the same way. **To uninstall**, run `sudo apt remove stremio`.

## Dev version: fewer extra packages (Ubuntu 26.04, Mint 27)

Stremio also has a [newer Linux app](https://github.com/Stremio/stremio-linux-shell), which it publishes as a Flatpak. The [`dev` branch](../../tree/dev) of this repo builds it as a normal `.deb`.

| | Normal (`stremio`) | Dev (`stremio-dev`) |
|---|---|---|
| Built with | Qt 5 | GTK 4, libadwaita, WebKitGTK |
| Extra packages on one Mint 27 laptop | 27 | 2 |
| Works on | Ubuntu 24.04, 26.04, Mint 22, 27 | Ubuntu 26.04, Mint 27 |

Get it from the newest [**Pre-release**](../../releases?q=prerelease%3Atrue) and install it the same way. It can be installed next to the normal version, but run only one at a time. If its streaming server is missing, run `sudo /usr/lib/stremio-dev/get-server`.

## Problems

- **"Streaming server is not available", or videos don't load:** the server may not have downloaded during installation. Run `sudo /opt/stremio/get-server`, then restart Stremio.
- **Anything else:** close Stremio, run `stremio` in a terminal, and [open an issue](../../issues) with what it prints and your system's version.

Only 64-bit Intel/AMD (`amd64`) packages are built. Other Ubuntu and Debian versions aren't tested.

## What is in the package

- Stremio's desktop app, compiled from its unmodified source except for two changes needed for libmpv2: its bundled libmpv 1 headers are replaced with your system's libmpv 2 ones, and one unused setting that libmpv 2 removed is dropped.
- **Not included:** Stremio's streaming server (`server.js`), because it is closed source. During installation it is downloaded from Stremio's own site and checked against a known checksum.

You can read exactly what happens in [`build.sh`](build.sh). Each release lists the commit it was built from and has a `SHA256SUMS` file.

## How the builds work

Every Monday, the [workflow](.github/workflows/build.yml) checks whether Stremio or its server has a new version. If so, it compiles both packages, installs each one in a clean system, and checks that Stremio starts and its server answers. They are only published if all of that works. The tests don't play a video.

To build it yourself with Docker:

```bash
docker run --rm -v "$PWD:/w" -w /w ubuntu:26.04 ./build.sh out
docker run --rm --shm-size=1g -v "$PWD:/w:ro" -w /w ubuntu:26.04 bash -c './test.sh out/*.deb'
```

If you fork this, start the workflow from **Actions → Build → Run workflow**. GitHub pauses scheduled workflows after 60 days without activity in a repo.

## License

Unofficial, and not connected to Stremio. The scripts here are under the [MIT license](LICENSE). Stremio's desktop app, and so the packages, are under GPL-3.0.
