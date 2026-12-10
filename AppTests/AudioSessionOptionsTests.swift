import AVFoundation
import XCTest
@testable import BetterWisper

/// Turning the session on must change nothing a person hears from another app's music.
final class AudioSessionOptionsTests: XCTestCase {
    private let options = AudioCapture.sessionOptions

    func testBluetoothHeadphonesAreNotSwitchedToTheHandsFreeProfile() {
        // The hands-free profile is the only one with a headset microphone, and it plays music
        // in telephone quality for as long as the session is on.
        XCTAssertFalse(options.contains(.allowBluetoothHFP))
    }

    func testMusicStaysOnBluetoothHeadphonesAndAirPlay() {
        // A session that records only plays to Bluetooth headphones or AirPlay when it says so;
        // without these the music would move to the phone's own speaker.
        XCTAssertTrue(options.contains(.allowBluetoothA2DP))
        XCTAssertTrue(options.contains(.allowAirPlay))
    }

    func testOtherAppsKeepPlayingOnTheSpeaker() {
        XCTAssertTrue(options.contains(.mixWithOthers), "Turning the session on would stop the music")
        XCTAssertTrue(options.contains(.defaultToSpeaker), "Music on the speaker would move to the earpiece")
    }
}
