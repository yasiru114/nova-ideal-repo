/// A check that the models keep everything the server sends. Used with
/// the captured answers in `test/fixtures` and, in the live contract
/// test, with answers fetched from a running backend.
library;

/// Fields the server sends that the app has no use for. They are listed
/// here so that the check stays strict about everything else.
const Set<String> ignoredOnPurpose = {
  // Who opened a ticket: shown to administrators. In the app the tickets
  // are always the signed-in user's own.
  'submittedById',
  'submittedByName',
  'submittedByRole',
  'submittedByPhone',
};

/// The fields in [sent] (the server's JSON) that are missing from [kept]
/// (the same object after `Model.fromJson(...).toJson()`). [at] names the
/// answer in the result, for example `students`.
///
/// A field goes missing when the model has no property for it, or when
/// the model did not understand the value, for example a status the
/// backend added later. Either way the API and the app have drifted
/// apart. Only the presence of each field is compared, not its text, so
/// `06:00:00` kept as `06:00` is fine.
Set<String> lostFields(Object? sent, Object? kept, String at) {
  if (sent is Map) {
    if (kept is! Map) return {at};
    return {
      for (final entry in sent.entries)
        if (entry.value != null &&
            entry.value != '' &&
            !ignoredOnPurpose.contains(entry.key))
          ...lostFields(entry.value, kept[entry.key], '$at.${entry.key}'),
    };
  }
  if (sent is List) {
    if (kept is! List || kept.length != sent.length) return {at};
    return {
      for (var i = 0; i < sent.length; i++)
        ...lostFields(sent[i], kept[i], '$at[]'),
    };
  }
  return kept == null ? {at} : const {};
}

/// [lostFields] for an answer that is one object or a list of objects.
/// [roundTrip] is `(json) => Model.fromJson(json).toJson()`.
Set<String> lostInAnswer(
  Object? sent,
  Map<String, dynamic> Function(Map<String, dynamic> json) roundTrip,
  String at,
) {
  final items = sent is List ? sent : [sent];
  return {
    for (final item in items)
      ...lostFields(item, roundTrip((item as Map).cast<String, dynamic>()), at),
  };
}
