/// [value] trimmed when it is a string with more than whitespace, else
/// null, so a blank feed field is left out rather than recorded empty.
String? jsonText(Object? value) =>
    value is String && value.trim().isNotEmpty ? value.trim() : null;
