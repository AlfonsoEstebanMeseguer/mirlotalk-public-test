import 'package:flutter/material.dart';

import '../../domain/account/account.dart';
import '../../domain/exam/control.dart';
import '../ui/kit.dart' show FeedbackKind, showFeedback;
import 'l10n.dart';

/// Shows [error] as an error toast, worded through [errorText].
void showError(BuildContext context, Object error) => showFeedback(context, errorText(context.l10n, error), kind: FeedbackKind.error);

/// Server and auth error codes -> user text. Unknown codes never leak raw.
String errorText(AppLocalizations l10n, Object error) {
  final code = switch (error) { AppFailure(:final code) => code, ControlError(:final code) => code, _ => '' };
  return switch (code) {
    'invalid_credentials' => l10n.errorInvalidCredentials,
    'email_not_confirmed' => l10n.errorEmailNotConfirmed,
    'email_exists' => l10n.errorEmailExists,
    'weak_password' => l10n.errorWeakPassword,
    'same_password' => l10n.errorSamePassword,
    'wrong_password' => l10n.errorWrongPassword,
    'rate_limited' => l10n.errorRateLimited,
    'email_unavailable' || 'no_email' => l10n.errorExportUnavailable,
    'invalid_code' => l10n.errorInvalidCode,
    'provider_failed' || 'auth_failed' => switch (error) {
        AppFailure(detail: final String detail) => '${l10n.errorSignInFailed} ($detail)',
        _ => l10n.errorSignInFailed,
      },
    'reauth_mismatch' => l10n.errorReauthMismatch,
    'reauth_unavailable' => l10n.errorReauthUnavailable,
    'reauth_required' => l10n.errorReauthRequired,
    'not_in_session' => l10n.errorNotInSession,
    'username_taken' || 'conflict' => l10n.errorUsernameTaken,
    'underage' => l10n.errorUnderage,
    'banned' => l10n.errorBanned,
    'not_eligible' => l10n.errorNotEligible,
    'overlap' => l10n.errorOverlap,
    'too_many_offers' => l10n.errorTooManyOffers,
    'offer_unavailable' || 'own_offer' => l10n.errorOfferUnavailable,
    'bad_time' || 'in_the_past' => l10n.errorBadTime,
    'already_accepted' => l10n.errorAlreadyAccepted,
    'slot_taken' => l10n.errorSlotTaken,
    'not_companion' => l10n.errorNotCompanion,
    'too_many_invites' => l10n.errorTooManyInvites,
    'too_many_companions' => l10n.errorTooManyCompanions,
    'session_not_ended' => l10n.errorSessionNotEnded,
    'window_too_short' || 'window_out_of_range' => l10n.errorWindow,
    'too_early' => l10n.errorTooEarly,
    'too_late' => l10n.errorTooLate,
    'not_pending' || 'not_confirmed' => l10n.errorNotPending,
    'partner_gone' => l10n.errorPartnerGone,
    'send_failed' => l10n.errorSendFailed,
    'bad_confirmation' => l10n.errorBadConfirmation,
    'upload_failed' || 'not_uploaded' || 'invalid_image' || 'image_unreadable' => l10n.errorPhotoUpload,
    'reader_speaking' => l10n.controlPauseReader,
    'not_leader' || 'not_pro' => l10n.errorNotLeader,
    'stale_control' => l10n.errorStaleControl,
    'partner_not_pro' => l10n.errorPartnerNotPro,
    'content_missing_partner' => l10n.errorContentMissingPartner,
    'out_of_range' || 'bad_delta' => l10n.errorControlRange,
    _ => l10n.errorGeneric,
  };
}
