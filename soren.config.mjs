// QA gates for Tilebreak — run with: node ../_shared/soren/soren.mjs run Tilebreak [suite…]
//
// Tilebreak is iOS + iPadOS only (one app target). The gates are the
// TilebreakTests unit suite per device family, the app-logic coverage
// ratchet, and the TilebreakUITests XCUITest suite per device family. The UI
// suite launches the app with `-UITestMode` (Debug-only: temp store +
// fixtures, throwaway settings, no Game Center, no review prompt; see
// Tilebreak/App/UITestMode.swift). Its iPad-only rotation tests skip on
// the iPhone.
export default {
  name: 'Tilebreak',
  suites: {
    // Store screenshots through Hank (iPhone, English): Hank boots/queues the simulator, pins the status bar, and rejects
    // leaked status bars, unsettled frames and blank frames. Any failed frame fails the suite.
    screenshots: { type: 'cmd', cmd: 'Tools/capture_screenshots_hank.sh', env: { CAP_DEVICES: 'iphone-6.9', CAP_LOCALES: '', HANK_SHOTS_OUT: 'soren-artifacts/hank-shots', KERN_SHOTS_OUT: 'soren-artifacts/hank-shots', SHOTS_DIR: 'soren-artifacts/hank-shots' }, description: 'Hank-driven iPhone store screenshots with capture guards', tags: ['screenshots'] },
    'screenshots-duo': { type: 'cmd', cmd: 'Tools/capture_duo_hank.sh', env: { CAP_LOCALES: '', HANK_SHOTS_OUT: 'soren-artifacts/hank-shots-duo', KERN_SHOTS_OUT: 'soren-artifacts/hank-shots-duo', HANK_DUO_OUT: 'soren-artifacts/hank-shots-duo' }, description: 'iPhone Duo cover + inner panels; Hank folds and unfolds the simulator', tags: ['duo'] },
    // The four XCTest suites run in the silent QA guest (never on the host): scripts/guest-suite.sh hands
    // itself to gate-in-guest, then runs xcodegen + `xcodebuild test` there with a fresh simulator.
    ios: {
      type: 'cmd', cmd: './scripts/guest-suite.sh', args: ['ios'],
      description: 'TilebreakTests unit suite on iPhone simulator (in the guest)',
      tags: ['regression'],
    },
    ipad: {
      // Exercises the iPad idiom paths in BoardMetrics and the BoardScene resize/rebuild tests.
      type: 'cmd', cmd: './scripts/guest-suite.sh', args: ['ipad'],
      description: 'TilebreakTests unit suite on iPad simulator (in the guest)',
      tags: ['regression'],
    },
    ui: {
      type: 'cmd', cmd: './scripts/guest-suite.sh', args: ['ui'],
      description: 'TilebreakUITests XCUITest suite on iPhone simulator (in the guest)',
      tags: ['regression'],
    },
    'ui-ipad': {
      // Adds the rotation tests.
      type: 'cmd', cmd: './scripts/guest-suite.sh', args: ['ui-ipad'],
      description: 'TilebreakUITests XCUITest suite on iPad simulator (in the guest)',
      tags: ['regression'],
    },
    coverage: {
      type: 'cmd', cmd: './scripts/coverage-check.sh',
      description: 'App-logic line-coverage ratchet (>= MIN_COVERAGE)',
    },
  },
  release: { requireGreen: ['ios', 'ipad', 'coverage', 'ui', 'ui-ipad'] },
};
