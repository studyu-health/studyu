import 'package:flutter/semantics.dart';

const bool kStudyuSemantics = bool.fromEnvironment('STUDYU_SEMANTICS');

SemanticsHandle? ensureSemanticsIfRequested({bool enabled = kStudyuSemantics}) {
  if (!enabled) return null;
  return SemanticsBinding.instance.ensureSemantics();
}
