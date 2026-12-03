// How every repository talks to the backend: Edge Functions and RPCs, with the
// server's error turned into an [AppFailure] whose code the UI maps to an i18n
// string. The raw server message never reaches the user.
import 'package:supabase_flutter/supabase_flutter.dart' as sb;

import '../../core/config/env.dart';
import '../../domain/account/account.dart';

/// The code for any error the app has no specific text for.
const serverErrorCode = 'server_error';

/// Postgres `unique_violation`: the row would duplicate a unique value.
const pgUniqueViolation = '23505';

/// The SQLSTATE our SQL functions raise business errors with; the message is
/// then a stable code such as `not_participant` (rules_helpers_onboarding).
const pgBusinessError = 'P0001';

/// How long a download from R2 may take to start before it counts as failed.
const downloadConnectTimeout = Duration(seconds: 10);

/// Builds a service that needs the backend, or returns `null` in offline mode.
///
/// Every repository provider goes through here (or, for auth and account,
/// through `oauthSignInProvider`, which does), so "no backend configured"
/// (offline practice, `Env.hasBackend` false) is decided in one place and
/// [build] only runs when `Supabase.initialize` did (main.dart).
T? withBackend<T>(T Function(sb.SupabaseClient client) build) =>
    Env.fromDefines.hasBackend ? build(sb.Supabase.instance.client) : null;

/// [time] as the server stores instants: UTC, ISO 8601.
String isoUtc(DateTime time) => time.toUtc().toIso8601String();

/// The instant in [row]'s [column], or `null` when the column is null.
///
/// Throws a [FormatException] when the value is not an ISO 8601 string.
DateTime? rowDate(Map<String, dynamic> row, String column) =>
    row[column] == null ? null : DateTime.parse(row[column] as String);

/// Calls the Edge Function [name] with [body].
///
/// Returns the JSON object it answered with (empty for an empty answer).
///
/// Throws an [AppFailure] with the function's own `{ error: code }`, or
/// [serverErrorCode] when the answer carries none or is not an object.
Future<Map<String, dynamic>> invokeFunction(sb.SupabaseClient client, String name, Map<String, Object?> body) async {
  final Object? data;
  try {
    data = (await client.functions.invoke(name, body: body)).data;
  } on sb.FunctionException catch (e) {
    final details = e.details;
    throw AppFailure(details is Map && details['error'] is String ? details['error'] as String : serverErrorCode);
  }
  if (data == null) return const {};
  if (data is! Map) throw const AppFailure(serverErrorCode);
  return data.cast<String, dynamic>();
}

/// Calls the SQL function [fn] for its effect, not its result.
///
/// Throws an [AppFailure]: the function's own code when it raised a business
/// error ([pgBusinessError]), [serverErrorCode] for anything else (the raw
/// Postgres message never reaches the user; unknown codes fall back to the
/// generic text in `errorText`).
Future<void> callRpc(sb.SupabaseClient client, String fn, Map<String, Object?> params) async {
  try {
    await client.rpc(fn, params: params);
  } on sb.PostgrestException catch (e) {
    throw AppFailure(e.code == pgBusinessError && e.message.isNotEmpty ? e.message : serverErrorCode);
  }
}

/// Rows of an RPC that returns a table, as one request.
///
/// A PostgREST builder re-sends the request every time it is awaited; this
/// awaits it exactly once.
Future<List<Map<String, dynamic>>> rpcRows(sb.SupabaseClient client, String fn, Map<String, dynamic> params) async =>
    ((await client.rpc(fn, params: params)) as List<dynamic>).cast<Map<String, dynamic>>();

/// Runs [a] and [b] at the same time and returns both results, in that order.
///
/// Rethrows the first error as is (unlike `(a, b).wait`, which wraps it in a
/// `ParallelWaitError`).
Future<(A, B)> bothAtOnce<A, B>(Future<A> a, Future<B> b) async {
  await Future.wait<Object?>([a, b]);
  return (await a, await b);
}
