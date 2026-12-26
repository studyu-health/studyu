import 'package:flutter/material.dart';
import 'package:studyu_designer_v2/common_views/field_hint.dart';

/// Whether [field] shows [text] as its hint, as plain text or as [FieldHint].
bool hasHint(TextField field, String text) {
  final hint = field.decoration?.hint;
  return field.decoration?.hintText == text ||
      (hint is FieldHint && hint.text == text);
}
