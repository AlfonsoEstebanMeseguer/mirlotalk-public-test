import 'package:flutter/widgets.dart';

import '../../l10n/app_localizations.dart';

export '../../l10n/app_localizations.dart';

/// `context.l10n`: the generated strings for the current locale.
extension L10nContext on BuildContext {
  /// The [AppLocalizations] of this context. Every UI string comes from here.
  AppLocalizations get l10n => AppLocalizations.of(this);
}
