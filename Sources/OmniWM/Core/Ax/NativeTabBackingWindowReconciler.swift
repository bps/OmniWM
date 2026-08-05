// SPDX-License-Identifier: GPL-2.0-only
// Copyright (C) 2026 BarutSRB — https://github.com/BarutSRB/OmniWM

import Foundation

struct NativeTabBackingWindowCandidate: Equatable {
    let token: WindowToken
    let title: String?
    let isOnKnownInactiveSpace: Bool

    init(
        token: WindowToken,
        title: String?,
        isOnKnownInactiveSpace: Bool = false
    ) {
        self.token = token
        self.title = title
        self.isOnKnownInactiveSpace = isOnKnownInactiveSpace
    }
}

enum NativeTabBackingWindowReconciler {
    static func staleTokens(
        candidates: [NativeTabBackingWindowCandidate],
        topLevelWindowIds: Set<Int>,
        nativeTabTitles: Set<String>
    ) -> [WindowToken] {
        guard !nativeTabTitles.isEmpty else { return [] }

        return candidates.compactMap { candidate in
            guard !candidate.isOnKnownInactiveSpace,
                  !topLevelWindowIds.contains(candidate.token.windowId),
                  let title = normalizedTitle(candidate.title),
                  nativeTabTitles.contains(title)
            else {
                return nil
            }
            return candidate.token
        }
    }

    static func isNativeWindowTabControl(
        role: String?,
        parentRole: String?,
        grandparentRole: String?
    ) -> Bool {
        if role == "AXTabButton" {
            return true
        }
        return role == "AXRadioButton"
            && parentRole == "AXTabGroup"
            && grandparentRole == "AXWindow"
    }

    static func normalizedTitle(_ title: String?) -> String? {
        guard let title else { return nil }
        let normalized = title.trimmingCharacters(in: .whitespacesAndNewlines)
        return normalized.isEmpty ? nil : normalized
    }
}
