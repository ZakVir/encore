import Foundation
import Testing
@testable import EncoreKit

@MainActor @Suite(.serialized) struct DraftsTests {
    @Test func editsStayOutOfTheMixUntilSaved() throws {
        let package = try SetEngineTests().makePackage()
        let url = package.url
        defer { Drafts.shared.discard(url) }
        let before = try Data(contentsOf: package.manifestURL)
        var edited = package.manifest
        edited.transitions[0].reason = "draft edit"
        try EncorePackage(url: url, manifest: edited).saveDraft()

        #expect(try Data(contentsOf: package.manifestURL) == before)          // the mix is untouched
        #expect(Drafts.shared.isEdited(url))
        #expect(try EncorePackage.loadWorking(from: url).manifest.transitions[0].reason == "draft edit")
        #expect(try EncorePackage.load(from: url).manifest.transitions[0].reason != "draft edit")
        #expect(FileManager.default.fileExists(atPath: Drafts.draftURL(for: url).path)) // recovery file

        try Drafts.shared.save(url)
        #expect(!Drafts.shared.isEdited(url))
        #expect(try EncorePackage.load(from: url).manifest.transitions[0].reason == "draft edit")
        #expect(!FileManager.default.fileExists(atPath: Drafts.draftURL(for: url).path))
    }

    @Test func writingTheSavedVersionClearsTheDraft() throws {
        let package = try SetEngineTests().makePackage()
        var edited = package.manifest
        edited.transitions[0].reason = "temp"
        try EncorePackage(url: package.url, manifest: edited).saveDraft()
        #expect(Drafts.shared.isEdited(package.url))
        try EncorePackage(url: package.url, manifest: package.manifest).saveDraft() // undo back to saved
        #expect(!Drafts.shared.isEdited(package.url))
    }

    @Test func discardKeepsTheSavedMix() throws {
        let package = try SetEngineTests().makePackage()
        let url = package.url
        var edited = package.manifest
        edited.transitions[0].reason = "thrown away"
        try EncorePackage(url: url, manifest: edited).saveDraft()
        Drafts.shared.discard(url)
        #expect(!Drafts.shared.isEdited(url))
        #expect(try EncorePackage.loadWorking(from: url).manifest == package.manifest)
    }

    @Test func liveStyleChangeIsUnsavedAndRecoverable() async throws {
        let engine = PlaybackEngine()
        let package = try SetEngineTests().makePackage()
        defer { Drafts.shared.discard(package.url) }
        engine.load(package)
        engine.play()
        let end = Date.now.addingTimeInterval(5)
        while engine.changeableTransition == nil, Date.now < end { try await Task.sleep(for: .milliseconds(100)) }
        let t = try #require(engine.changeableTransition)
        let style: Technique = t.technique == .echoOut ? .blend : .echoOut
        #expect(engine.changeUpcomingTransition(to: style))
        engine.stop()
        #expect(try EncorePackage.load(from: package.url).manifest.transitions.first { $0.id == t.id }?.technique == t.technique)
        // After a crash, reopening picks the edit back up.
        #expect(try EncorePackage.loadWorking(from: package.url).manifest.transitions.first { $0.id == t.id }?.technique == style)
    }
}
