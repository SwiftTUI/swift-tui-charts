# Development

## Toolchain

Use `swiftly` to manage Swift. The pinned version is in `.swift-version`.
Always build and run tests through `swiftly run swift ...`.

## Gates

- `Scripts/native_gate.sh`: runs `chart-gallery --list` and
  `chart-gallery --help`, then `swift test` and the public API baseline
  check. The repository CI runs this gate. The SwiftTUI org root runs it as
  `//:swift_tui_charts_native_gate`.
- `.github/workflows/test.yml`: fresh-clone verification. Every push and
  pull request runs the Linux gate and a `wasm32-wasi` cross-compile of the
  `SwiftTUICharts` target. The macOS gate runs nightly (skipping itself when
  nothing has landed since its last green run), on every release tag, and
  on `workflow_dispatch`; the Linux release-configuration build runs on tags
  and dispatch only. The release build includes the gallery. The WASI lane
  builds the library target alone: the gallery uses the `SwiftTUI` product,
  which has targets that do not build for WASI.

## Chart gallery

```bash
swiftly run swift run -c release chart-gallery             # Open on the first chart
swiftly run swift run -c release chart-gallery line-chart  # Open on a named chart
swiftly run swift run --package-path Gallery chart-gallery --list                 # Print the names and exit
```

The up and down arrows browse, Space or a click on the stage moves the chart
to its next reading, and `q` or Ctrl-C quits. Run the release configuration to
look at motion: a frame of a chart takes a tenth of a second or more in a debug
build.

To add a chart to the gallery:

1. Add a case to `GalleryChart` with its `title`, `view`, `height`, `summary`
   and `code`.
2. Build the chart in `GalleryChartView`, in `ChartStage.swift`, in a case of
   its own that starts with the comment `// snippet: <name>`, where the name
   is the raw value of the case. Copy the lines below the comment to `code`.
3. Add the data to `Reading` and to each of the three readings in
   `Microgrid.swift`. A chart has room for 52 by 12 cells, and its code for six
   lines of 78 columns.

`GalleryTests` fails when a public chart view has no entry, when the code of an
entry differs from the lines that build its chart, and when a chart does not
fit the stage. Its tests build the screen with `animation: nil`, so a change of
reading is one frame whether or not the chart animates. One test,
`animatedReading`, runs the animation of the app to its end.

`ChartStage(chart:dataset:size:)` renders one chart on its background with no
screen around it. Use it to capture a picture of a chart.

## Rendered-text fixtures

`ChartRenderedTextFixtureTests` compares every chart case against
checked-in fixtures for five terminal capability profiles. Treat fixture
changes as evidence, not housekeeping. A fixture diff means that user-visible
output changed. Put the diff in a reviewed commit that explains the change.

To re-record after an intentional change:

```bash
Scripts/record_rendered_text_fixtures.sh
```

`Scripts/check_rendered_text_fixture_matrix.sh` enforces that every fixture
directory carries exactly the supported profile set.

## Public API baseline

The baseline process and policy live in [PUBLIC-API.md](PUBLIC-API.md).
Regenerate with `Scripts/generate_public_api_baseline.sh` and commit the
baseline diff with the API change.

## Releases

SwiftTUICharts versions independently. The manifest accepts compatible
`swift-tui` releases up to the next major. The org coordination root owns
component release qualification and pin checks. See [COMPATIBILITY.md](COMPATIBILITY.md)
for the supported public and SPI contracts.
