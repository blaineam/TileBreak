// QA gates for Tilebreak — run with: node ../_shared/soren/soren.mjs run Tilebreak [suite…]
//
// Tilebreak is iOS + iPadOS only (one app target). The gates are the
// TilebreakTests unit suite per device family, the app-logic coverage
// ratchet, and the TilebreakUITests XCUITest suite per device family. The UI
// suite launches the app with `-UITestMode` (Debug-only: temp store +
// fixtures, throwaway settings, no Game Center, no review prompt; see
// Tilebreak/App/UITestMode.swift). Its iPad-only rotation tests skip on
// the iPhone.
//
// Simulators are picked by UDID, not name: this machine has two
// "iPhone 17 Pro" and two "iPad Pro 13-inch (M5)" iOS 27 simulators, and
// soren's best-effort `simctl boot <name>` could start the wrong one.
export default {
  name: 'Tilebreak',
  suites: {
    ios: {
      buildGroup: 'ios',   // one compile shared by ios, ipad, ui, ui-ipad (same scheme, platform, signing)
      type: 'xcodebuild-test',
      project: 'Tilebreak.xcodeproj', scheme: 'Tilebreak',
      // iPhone 17 Pro, iOS 27.0
      destination: 'platform=iOS Simulator,id=D2C65898-4792-4779-AF15-FAD0F363DA53',
      xcodegen: true,
      extraArgs: ['-only-testing:TilebreakTests', '-parallel-testing-enabled', 'NO'],
      description: 'TilebreakTests unit suite on iPhone simulator',
      tags: ['regression'],
    },
    ipad: {
      buildGroup: 'ios',   // one compile shared by ios, ipad, ui, ui-ipad (same scheme, platform, signing)
      type: 'xcodebuild-test',
      project: 'Tilebreak.xcodeproj', scheme: 'Tilebreak',
      // iPad Pro 13-inch (M5), iOS 27.0 — exercises the iPad idiom paths in
      // BoardMetrics and the BoardScene resize/rebuild tests.
      destination: 'platform=iOS Simulator,id=0FFBB0CF-E96C-4DBB-8E93-3E4AE7A728E1',
      xcodegen: true,
      extraArgs: ['-only-testing:TilebreakTests', '-parallel-testing-enabled', 'NO'],
      description: 'TilebreakTests unit suite on iPad simulator',
      tags: ['regression'],
    },
    ui: {
      buildGroup: 'ios',   // one compile shared by ios, ipad, ui, ui-ipad (same scheme, platform, signing)
      type: 'xcodebuild-test',
      project: 'Tilebreak.xcodeproj', scheme: 'Tilebreak',
      // iPhone 17 Pro, iOS 27.0
      destination: 'platform=iOS Simulator,id=D2C65898-4792-4779-AF15-FAD0F363DA53',
      xcodegen: true,
      extraArgs: ['-only-testing:TilebreakUITests', '-parallel-testing-enabled', 'NO'],
      description: 'TilebreakUITests XCUITest suite on iPhone simulator',
      tags: ['regression'],
    },
    'ui-ipad': {
      buildGroup: 'ios',   // one compile shared by ios, ipad, ui, ui-ipad (same scheme, platform, signing)
      type: 'xcodebuild-test',
      project: 'Tilebreak.xcodeproj', scheme: 'Tilebreak',
      // iPad Pro 13-inch (M5), iOS 27.0 — adds the rotation tests.
      destination: 'platform=iOS Simulator,id=0FFBB0CF-E96C-4DBB-8E93-3E4AE7A728E1',
      xcodegen: true,
      extraArgs: ['-only-testing:TilebreakUITests', '-parallel-testing-enabled', 'NO'],
      description: 'TilebreakUITests XCUITest suite on iPad simulator',
      tags: ['regression'],
    },
    coverage: {
      type: 'cmd', cmd: './scripts/coverage-check.sh',
      description: 'App-logic line-coverage ratchet (>= MIN_COVERAGE)',
    },
  },
  release: { requireGreen: ['ios', 'ipad', 'coverage', 'ui', 'ui-ipad'] },
};
