import 'package:flutter/material.dart';

/// Visual hint for [InputDecoration.hint] that is left out of the field's
/// accessible name, so the name stays the same when the field is empty.
class const FieldHint(final String text, {super.key}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    // InputDecorator applies this limit to hintText only.
    final maxLines = context
        .findAncestorWidgetOfExactType<TextField>()
        ?.maxLines;
    return ExcludeSemantics(
      child: Text(
        text,
        maxLines: maxLines,
        overflow: maxLines == null ? null : TextOverflow.ellipsis,
        style: theme.textTheme.bodyLarge!.merge(
          theme.inputDecorationTheme.hintStyle,
        ),
      ),
    );
  }
}
