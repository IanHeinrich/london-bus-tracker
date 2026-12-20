/// [value] trimmed, when it is a string with anything in it; null otherwise.
String? nonEmpty(Object? value) {
  if (value is! String) return null;
  final trimmed = value.trim();
  return trimmed.isEmpty ? null : trimmed;
}
