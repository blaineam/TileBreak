// QA gates for Tilebreak — run with: node ../_shared/soren/soren.mjs run Tilebreak [suite…]
//
// Tilebreak is iOS + iPadOS only (one app target, one XCTest bundle, no UI
// tests), so the gates are the TilebreakTests unit suite per device family
// plus the app-logic coverage ratchet.
//
// Simulators are picked by UDID, not name: this machine has two
// "iPhone 17 Pro" and two "iPad Pro 13-inch (M5)" iOS 27 simulators, and
// soren's best-effort `simctl boot <name>` could start the wrong one.
export default {
  name: 'Tilebreak',
  suites: {
    ios: {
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
    coverage: {
      type: 'cmd', cmd: './scripts/coverage-check.sh',
      description: 'App-logic line-coverage ratchet (>= MIN_COVERAGE)',
    },
  },
  release: { requireGreen: ['ios', 'ipad', 'coverage'] },
};
