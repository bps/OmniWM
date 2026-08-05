// SPDX-License-Identifier: GPL-2.0-only
// Copyright (C) 2026 BarutSRB — https://github.com/BarutSRB/OmniWM

@testable import OmniWM
import XCTest

final class NativeTabBackingWindowReconcilerTests: XCTestCase {
    func testRecognizesGhosttyRadioButtonInWindowLevelTabGroup() {
        XCTAssertTrue(NativeTabBackingWindowReconciler.isNativeWindowTabControl(
            role: "AXRadioButton",
            parentRole: "AXTabGroup",
            grandparentRole: "AXWindow"
        ))
    }

    func testRejectsRadioButtonsOutsideWindowLevelTabGroup() {
        XCTAssertFalse(NativeTabBackingWindowReconciler.isNativeWindowTabControl(
            role: "AXRadioButton",
            parentRole: "AXGroup",
            grandparentRole: "AXWindow"
        ))
        XCTAssertFalse(NativeTabBackingWindowReconciler.isNativeWindowTabControl(
            role: "AXRadioButton",
            parentRole: "AXTabGroup",
            grandparentRole: "AXGroup"
        ))
    }

    func testPreservesExistingTabButtonRecognition() {
        XCTAssertTrue(NativeTabBackingWindowReconciler.isNativeWindowTabControl(
            role: "AXTabButton",
            parentRole: nil,
            grandparentRole: nil
        ))
    }

    func testRemovesMissingWindowWhoseTitleIsRepresentedByNativeTab() {
        let canonical = WindowToken(pid: 10, windowId: 100)
        let backing = WindowToken(pid: 10, windowId: 101)

        let stale = NativeTabBackingWindowReconciler.staleTokens(
            candidates: [
                .init(token: canonical, title: "Active tab"),
                .init(token: backing, title: "Absorbed tab")
            ],
            topLevelWindowIds: [canonical.windowId],
            nativeTabTitles: ["Active tab", "Absorbed tab"]
        )

        XCTAssertEqual(stale, [backing])
    }

    func testKeepsTopLevelWindowEvenWhenTitleMatchesTab() {
        let token = WindowToken(pid: 10, windowId: 100)

        let stale = NativeTabBackingWindowReconciler.staleTokens(
            candidates: [.init(token: token, title: "Tab")],
            topLevelWindowIds: [token.windowId],
            nativeTabTitles: ["Tab"]
        )

        XCTAssertTrue(stale.isEmpty)
    }

    func testKeepsMissingWindowWithoutPositiveTabTitleEvidence() {
        let token = WindowToken(pid: 10, windowId: 100)

        XCTAssertTrue(NativeTabBackingWindowReconciler.staleTokens(
            candidates: [.init(token: token, title: "Other window")],
            topLevelWindowIds: [],
            nativeTabTitles: ["Tab"]
        ).isEmpty)
        XCTAssertTrue(NativeTabBackingWindowReconciler.staleTokens(
            candidates: [.init(token: token, title: nil)],
            topLevelWindowIds: [],
            nativeTabTitles: ["Tab"]
        ).isEmpty)
    }

    func testKeepsMatchingBackingWindowOnKnownInactiveSpace() {
        let token = WindowToken(pid: 10, windowId: 100)

        let stale = NativeTabBackingWindowReconciler.staleTokens(
            candidates: [
                .init(
                    token: token,
                    title: "Absorbed tab",
                    isOnKnownInactiveSpace: true
                )
            ],
            topLevelWindowIds: [],
            nativeTabTitles: ["Absorbed tab"]
        )

        XCTAssertTrue(stale.isEmpty)
    }

    func testNormalizesSurroundingWhitespace() {
        let token = WindowToken(pid: 10, windowId: 100)

        let stale = NativeTabBackingWindowReconciler.staleTokens(
            candidates: [.init(token: token, title: "  Absorbed tab\n")],
            topLevelWindowIds: [],
            nativeTabTitles: ["Absorbed tab"]
        )

        XCTAssertEqual(stale, [token])
    }
}
