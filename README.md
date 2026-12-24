# Battery Death

I have a tendency to dismiss the low battery notification and then neglect to plug
my computer in. This is made worse by the really good battery life that lets me
continue ignoring it for up to an hour(!!) before it inevitably shuts down and I
scramble to find my charger.

*Battery Death* is an unobtrusive menubar app that then becomes very intrusive once
you're low on battery. It adds a video-game-esque red vignette around the screen,
increasing in intensity as your computer dies. Just plug it in already!

![Screenshot of the app in use; a red vignette envelops the screen.](./Resources/Screenshot.png)


## Installation

Download the latest Apple Silicon `.dmg` from [GitHub Releases](https://github.com/qjack001/battery-death/releases), open it, and drag **Battery Death.app** into **Applications**.

Because releases are ad-hoc signed (not notarized by Apple), macOS Gatekeeper may block the first launch. Either click **Open Anyway** in **System Settings → Privacy & Security**, or run:

```sh
xattr -cr "/Applications/Battery Death.app"
```


## Local development

Requires:
- macOS 13.0 (Ventura) or newer
- Xcode Command Line Tools (`xcode-select --install`) with Swift 6.0+

```sh
make test # run unit tests
make app  # build dist/Battery Death.app
make dmg  # build and package dist/Battery-Death-*.dmg
```

To build and install, run:

```sh
make install
```

And then find the app in your Applications folder and open it.


## Releases

The GitHub Actions workflow ([`.github/workflows/build.yml`](.github/workflows/build.yml)) runs tests and builds an Apple Silicon (`arm64`) `.dmg` on pushes/PRs to `main`. To publish a GitHub Release automatically, push a version tag (e.g., `git tag v1.0.0 && git push origin v1.0.0`) or trigger the workflow manually with `publish_release` enabled.
