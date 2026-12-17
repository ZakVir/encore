import Testing
@testable import EncoreKit

struct BackupStartTests {
    @Test func oneSetFollowsTheNight() {
        #expect(PlaybackEngine.backupStart(mixTime: 600, backupLength: 3600, setCount: 1) == 600)
        #expect(PlaybackEngine.backupStart(mixTime: 600, backupLength: 3600, setCount: 0) == 600)
    }

    @Test func severalSetsStartTheRecordingFromTheTop() {
        // Welcome left early: the night's clock no longer matches any fixed recording.
        #expect(PlaybackEngine.backupStart(mixTime: 2 * 3600 + 120, backupLength: 2 * 3600, setCount: 10) == 0)
        #expect(PlaybackEngine.backupStart(mixTime: 300, backupLength: 7200, setCount: 10) == 0)
    }

    @Test func neverPastTheEnd() {
        #expect(PlaybackEngine.backupStart(mixTime: 7300, backupLength: 7200, setCount: 1) == 0)
    }
}
