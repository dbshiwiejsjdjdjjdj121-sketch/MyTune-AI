//
//  L10n.swift
//  MyTune AI
//
//  Single entry point for localized strings. Uses LanguageManager's bundle.
//

import Foundation
import SwiftUI

enum L10n {
    /// Look up localized string for key in the current app language bundle.
    static func tr(_ key: String) -> String {
        NSLocalizedString(
            key,
            bundle: LanguageManager.shared.bundle,
            comment: ""
        )
    }
}

// MARK: - Semantic keys (Settings, Tabs, Common)

extension L10n {
    enum Settings {
        static var title: String { tr("settings.title") }
        static var account: String { tr("settings.account") }
        static var signInMethod: String { tr("settings.signInMethod") }
        static var subscription: String { tr("settings.subscription") }
        static var storage: String { tr("settings.storage") }
        static var offlineLibrary: String { tr("settings.offlineLibrary") }
        static var storageFooter: String { tr("settings.storageFooter") }
        static var legal: String { tr("settings.legal") }
        static var privacyPolicy: String { tr("settings.privacyPolicy") }
        static var termsOfService: String { tr("settings.termsOfService") }
        static var legalFooter: String { tr("settings.legalFooter") }
        static var dangerZone: String { tr("settings.dangerZone") }
        static var deleteAccount: String { tr("settings.deleteAccount") }
        static var dangerZoneFooterGuest: String { tr("settings.dangerZoneFooterGuest") }
        static var dangerZoneFooterSignedIn: String { tr("settings.dangerZoneFooterSignedIn") }
        static var language: String { tr("settings.language") }
        static var languageSystemDefault: String { tr("settings.languageSystemDefault") }
        static var localSongsCountFormat: String { tr("settings.localSongsCountFormat") }
        static var usageInfoManaged: String { tr("settings.usageInfoManaged") }
        static var deleteConfirmGuest: String { tr("settings.deleteConfirmGuest") }
        static var deleteConfirmSignedIn: String { tr("settings.deleteConfirmSignedIn") }
        static var accountDeletedSuccess: String { tr("settings.accountDeletedSuccess") }
        static var deleteAccountFailed: String { tr("settings.deleteAccountFailed") }
    }

    enum Tab {
        static var listen: String { tr("tab.listen") }
        static var gallery: String { tr("tab.gallery") }
        static var settings: String { tr("tab.settings") }
    }

    enum Common {
        static var appName: String { tr("common.appName") }
        static var free: String { tr("common.free") }
        static var ok: String { tr("common.ok") }
        static var cancel: String { tr("common.cancel") }
        static var delete: String { tr("common.delete") }
        static var success: String { tr("common.success") }
        static var error: String { tr("common.error") }
        static var unknownError: String { tr("common.unknownError") }
        static var defaultSongTitle: String { tr("common.defaultSongTitle") }
        static var nowPlaying: String { tr("common.nowPlaying") }
        static var secondsShort: String { tr("common.secondsShort") }
        static var openInBrowser: String { tr("common.openInBrowser") }
        static var shareSong: String { tr("common.shareSong") }
        static var shareOptionAudio: String { tr("common.shareOptionAudio") }
        static var shareOptionVideo: String { tr("common.shareOptionVideo") }
        static var shareVideoPreparing: String { tr("common.shareVideoPreparing") }
    }

    enum Home {
        static var greetingLateNight: String { tr("home.greetingLateNight") }
        static var greetingMorning: String { tr("home.greetingMorning") }
        static var greetingAfternoon: String { tr("home.greetingAfternoon") }
        static var greetingEvening: String { tr("home.greetingEvening") }
        static var greetingLateNightAlt: String { tr("home.greetingLateNightAlt") }
        static var promptShare: String { tr("home.promptShare") }
        static var secondsRemaining: String { tr("home.secondsRemaining") }
        static var freeSongsUsed: String { tr("home.freeSongsUsed") }
        static var subscribeToContinue: String { tr("home.subscribeToContinue") }
        static var needToKnowYou: String { tr("home.needToKnowYou") }
        static var subscribeToPro: String { tr("home.subscribeToPro") }
        static var gettingReady: String { tr("home.gettingReady") }
        static var listeningHere: String { tr("home.listeningHere") }
        static var tapToShare: String { tr("home.tapToShare") }
        static var quotaFormat: String { tr("home.quotaFormat") }
        static var alertErrorTitle: String { tr("home.alertErrorTitle") }
        static var alertSuccessTitle: String { tr("home.alertSuccessTitle") }
        static var alertSuccessMessage: String { tr("home.alertSuccessMessage") }
        static var alertPermissionTitle: String { tr("home.alertPermissionTitle") }
        static var alertOpenSettings: String { tr("home.alertOpenSettings") }
        static var alertPermissionMessage: String { tr("home.alertPermissionMessage") }
        static var uploadingReceiving: String { tr("home.uploadingReceiving") }
        // Error / disabled reasons (ViewModel)
        static var disabledReasonNeedToKnowYou: String { tr("home.disabledReasonNeedToKnowYou") }
        static var disabledReasonSubscription: String { tr("home.disabledReasonSubscription") }
        static var errorLimitToday: String { tr("home.errorLimitToday") }
        static var errorSignInRequired: String { tr("home.errorSignInRequired") }
        static var errorFreeSongsUsed: String { tr("home.errorFreeSongsUsed") }
        static var errorLimitRest: String { tr("home.errorLimitRest") }
        static var errorUpgradePro: String { tr("home.errorUpgradePro") }
        static var errorGenericRetry: String { tr("home.errorGenericRetry") }
        static var errorConnection: String { tr("home.errorConnection") }
        static var errorSongFailed: String { tr("home.errorSongFailed") }
        static var errorLoadSongData: String { tr("home.errorLoadSongData") }
        static var errorLoadSong: String { tr("home.errorLoadSong") }
    }

    enum Library {
        static var loadingMessage: String { tr("library.loadingMessage") }
        static var emptyTitle: String { tr("library.emptyTitle") }
        static var emptySubtitle: String { tr("library.emptySubtitle") }
        static var connectionIssue: String { tr("library.connectionIssue") }
        static var unableToConnect: String { tr("library.unableToConnect") }
        static var localFallbackMessage: String { tr("library.localFallbackMessage") }
        static var ourGallery: String { tr("library.ourGallery") }
        // Error messages (ViewModel)
        static var errorConnection: String { tr("library.errorConnection") }
        static var errorRemoveSong: String { tr("library.errorRemoveSong") }
        static var playbackErrorConnection: String { tr("library.playbackErrorConnection") }
        static var playbackErrorReachMelody: String { tr("library.playbackErrorReachMelody") }
        static var playbackErrorNetworkUnavailable: String { tr("library.playbackErrorNetworkUnavailable") }
        static var playbackErrorDownloadFailedFormat: String { tr("library.playbackErrorDownloadFailedFormat") }
    }

    enum Auth {
        static var tagline: String { tr("auth.tagline") }
        static var continueWithGoogle: String { tr("auth.continueWithGoogle") }
        static var continueAsGuest: String { tr("auth.continueAsGuest") }
    }

    enum Onboarding {
        static var title1: String { tr("onboarding.title1") }
        static var subtitle1: String { tr("onboarding.subtitle1") }
        static var title2: String { tr("onboarding.title2") }
        static var subtitle2: String { tr("onboarding.subtitle2") }
        static var title3: String { tr("onboarding.title3") }
        static var subtitle3: String { tr("onboarding.subtitle3") }
        static var buttonMeetLyra: String { tr("onboarding.buttonMeetLyra") }
    }

    enum Composing {
        static var message1Title: String { tr("composing.message1Title") }
        static var message1Subtitle: String { tr("composing.message1Subtitle") }
        static var message2Title: String { tr("composing.message2Title") }
        static var message2Subtitle: String { tr("composing.message2Subtitle") }
        static var message3Title: String { tr("composing.message3Title") }
        static var message3Subtitle: String { tr("composing.message3Subtitle") }
        static var message4Title: String { tr("composing.message4Title") }
        static var message4Subtitle: String { tr("composing.message4Subtitle") }
        static var message5Title: String { tr("composing.message5Title") }
        static var message5Subtitle: String { tr("composing.message5Subtitle") }
    }

    enum Hints {
        static var hint1: String { tr("hints.1") }
        static var hint2: String { tr("hints.2") }
        static var hint3: String { tr("hints.3") }
        static var hint4: String { tr("hints.4") }
        static var hint5: String { tr("hints.5") }
        static var hint6: String { tr("hints.6") }
    }

    enum Resting {
        static var title: String { tr("resting.title") }
        static var subtitle: String { tr("resting.subtitle") }
        static var button: String { tr("resting.button") }
    }

    enum Player {
        static var downloadingMessage: String { tr("player.downloadingMessage") }
    }

    enum SongCard {
        static var pendingMessage: String { tr("songCard.pendingMessage") }
    }

    enum SignInSheet {
        static var guestAccount: String { tr("signInSheet.guestAccount") }
        static var signedIn: String { tr("signInSheet.signedIn") }
        static var methodFormat: String { tr("signInSheet.methodFormat") }
        static var guestAboutTitle: String { tr("signInSheet.guestAboutTitle") }
        static var guestStoredLocally: String { tr("signInSheet.guestStoredLocally") }
        static var guestTemporary: String { tr("signInSheet.guestTemporary") }
        static var guestDataMayBeLost: String { tr("signInSheet.guestDataMayBeLost") }
        static var guestUpgradePrompt: String { tr("signInSheet.guestUpgradePrompt") }
        static var continueWithApple: String { tr("signInSheet.continueWithApple") }
        static var signedInSecurelyFormat: String { tr("signInSheet.signedInSecurelyFormat") }
        static var creationsSynced: String { tr("signInSheet.creationsSynced") }
        static var accountTitle: String { tr("signInSheet.accountTitle") }
        static var done: String { tr("signInSheet.done") }
    }

    enum Subscription {
        static var title: String { tr("subscription.title") }
        static var restore: String { tr("subscription.restore") }
        static var done: String { tr("subscription.done") }
        static var currentPlanFree: String { tr("subscription.currentPlanFree") }
        static var currentPlanPro: String { tr("subscription.currentPlanPro") }
        static var benefitsTitle: String { tr("subscription.benefitsTitle") }
        static var freeFeature1: String { tr("subscription.freeFeature1") }
        static var freeFeature2: String { tr("subscription.freeFeature2") }
        static var freeFeature3: String { tr("subscription.freeFeature3") }
        static var proFeature1: String { tr("subscription.proFeature1") }
        static var proFeature1Subtitle: String { tr("subscription.proFeature1Subtitle") }
        static var proFeature2: String { tr("subscription.proFeature2") }
        static var proFeature3: String { tr("subscription.proFeature3") }
        static var proFeature4: String { tr("subscription.proFeature4") }
        static var purchaseSuccessTitle: String { tr("subscription.purchaseSuccessTitle") }
        static var purchaseSuccessMessage: String { tr("subscription.purchaseSuccessMessage") }
        static var purchaseFailedTitle: String { tr("subscription.purchaseFailedTitle") }
        static var purchaseFailedDefaultMessage: String { tr("subscription.purchaseFailedDefaultMessage") }
        static var restoreSuccessTitle: String { tr("subscription.restoreSuccessTitle") }
        static var restoreSuccessMessage: String { tr("subscription.restoreSuccessMessage") }
        static var legalIntro: String { tr("subscription.legalIntro") }
        static var legalPrivacy: String { tr("subscription.legalPrivacy") }
        static var legalTermsOfUse: String { tr("subscription.legalTermsOfUse") }
        static var legalEula: String { tr("subscription.legalEula") }
        static var legalAutoRenew: String { tr("subscription.legalAutoRenew") }
        static var alreadySubscribedFormat: String { tr("subscription.alreadySubscribedFormat") }
        static var packageWeekly: String { tr("subscription.packageWeekly") }
        static var packageMonthly: String { tr("subscription.packageMonthly") }
        static var packageYearly: String { tr("subscription.packageYearly") }
        static var packageGeneric: String { tr("subscription.packageGeneric") }
        static var periodPerWeek: String { tr("subscription.periodPerWeek") }
        static var periodPerMonth: String { tr("subscription.periodPerMonth") }
        static var periodPerYear: String { tr("subscription.periodPerYear") }
        static var badgeBestValue: String { tr("subscription.badgeBestValue") }
        static var badgePopular: String { tr("subscription.badgePopular") }
        static var savingsYearly: String { tr("subscription.savingsYearly") }
        static var offeringsUnavailable: String { tr("subscription.offeringsUnavailable") }
        static var packageNotFound: String { tr("subscription.packageNotFound") }
    }

    enum Privacy {
        static var title: String { tr("privacy.title") }
        static var effectiveDate: String { tr("privacy.effectiveDate") }
        static var section1Title: String { tr("privacy.section1Title") }
        static var section1Content: String { tr("privacy.section1Content") }
        static var section2Title: String { tr("privacy.section2Title") }
        static var section2Content: String { tr("privacy.section2Content") }
        static var section3Title: String { tr("privacy.section3Title") }
        static var section3Content: String { tr("privacy.section3Content") }
        static var section4Title: String { tr("privacy.section4Title") }
        static var section4Content: String { tr("privacy.section4Content") }
        static var section5Title: String { tr("privacy.section5Title") }
        static var section5Content: String { tr("privacy.section5Content") }
        static var section6Title: String { tr("privacy.section6Title") }
        static var section6Content: String { tr("privacy.section6Content") }
    }

    enum Terms {
        static var title: String { tr("terms.title") }
        static var effectiveDate: String { tr("terms.effectiveDate") }
        static var section1Title: String { tr("terms.section1Title") }
        static var section1Content: String { tr("terms.section1Content") }
        static var section2Title: String { tr("terms.section2Title") }
        static var section2Content: String { tr("terms.section2Content") }
        static var section3Title: String { tr("terms.section3Title") }
        static var section3Content: String { tr("terms.section3Content") }
        static var section4Title: String { tr("terms.section4Title") }
        static var section4Content: String { tr("terms.section4Content") }
        static var section5Title: String { tr("terms.section5Title") }
        static var section5Content: String { tr("terms.section5Content") }
        static var section6Title: String { tr("terms.section6Title") }
        static var section6Content: String { tr("terms.section6Content") }
    }
}
