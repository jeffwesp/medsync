// ---------------------------------------------------------------------------
// Smart Search Parser
// ---------------------------------------------------------------------------
//
// Recognises a small set of natural-language-ish query patterns and maps
// them to typed [SearchIntent] values.  The caller dispatches each intent to
// the correct DAO method.
//
// Recognised patterns (case-insensitive):
//  • "diabetic patients" / "diabetes patients"
//      → ConditionSearchIntent('diabetes')
//  • "diabetic patients with bp above N" / "with bp above N"
//      → DiabeticWithBpIntent(threshold: N)
//  • "hypertensive patients" / "hypertension patients"
//      → HypertensiveIntent()
//  • anything else
//      → PlainSearchIntent(query)
//
// ---------------------------------------------------------------------------

/// Sealed base class for all recognised search intents.
sealed class SearchIntent {}

/// Plain name / phone search — the original Day 1 behaviour.
class PlainSearchIntent extends SearchIntent {
  PlainSearchIntent(this.query);
  final String query;
}

/// Filter patients whose existingConditions contains [condition].
class ConditionSearchIntent extends SearchIntent {
  ConditionSearchIntent(this.condition);
  final String condition;
}

/// Filter diabetic patients whose most-recent BP systolic > [threshold].
class DiabeticWithBpIntent extends SearchIntent {
  DiabeticWithBpIntent({required this.threshold});
  final int threshold;
}

/// Filter hypertensive patients (condition OR BP systolic ≥ 140).
class HypertensiveIntent extends SearchIntent {}

// ---------------------------------------------------------------------------
// Parser
// ---------------------------------------------------------------------------

abstract final class SmartSearchParser {
  // Regex for "diabetic/diabetes patients with bp above N" patterns.
  static final _diabeticBpPattern = RegExp(
    r'(?:diabet(?:ic|es)\s+)?(?:patients?\s+)?with\s+bp\s+above\s+(\d+)',
    caseSensitive: false,
  );

  // Regex for plain "diabetic / diabetes patients".
  static final _diabeticPattern = RegExp(
    r'\bdiabet(?:ic|es)\b',
    caseSensitive: false,
  );

  // Regex for "hypertensive / hypertension patients".
  static final _hypertensivePattern = RegExp(
    r'\bhypertens(?:ive|ion)\b',
    caseSensitive: false,
  );

  /// Parse [query] and return the most specific matching [SearchIntent].
  static SearchIntent parse(String query) {
    final q = query.trim();
    if (q.isEmpty) return PlainSearchIntent(q);

    // ── Diabetic + BP threshold (most specific — check first) ─────────────
    final bpMatch = _diabeticBpPattern.firstMatch(q);
    if (bpMatch != null) {
      final threshold = int.tryParse(bpMatch.group(1) ?? '') ?? 0;
      return DiabeticWithBpIntent(threshold: threshold);
    }

    // ── Just "diabetic/diabetes" ──────────────────────────────────────────
    if (_diabeticPattern.hasMatch(q)) {
      return ConditionSearchIntent('diabetes');
    }

    // ── "hypertensive / hypertension" ─────────────────────────────────────
    if (_hypertensivePattern.hasMatch(q)) {
      return HypertensiveIntent();
    }

    // ── Fall-back: plain name / phone search ──────────────────────────────
    return PlainSearchIntent(q);
  }

  /// Returns a short human-readable label describing the active smart filter,
  /// or null if the intent is a plain search.
  static String? activeFilterLabel(SearchIntent intent) => switch (intent) {
        PlainSearchIntent() => null,
        ConditionSearchIntent(condition: final c) =>
          'Filter: ${_capitalize(c)} patients',
        DiabeticWithBpIntent(threshold: final t) =>
          'Filter: Diabetic with BP > $t',
        HypertensiveIntent() => 'Filter: Hypertensive patients',
      };

  static String _capitalize(String s) =>
      s.isEmpty ? s : '${s[0].toUpperCase()}${s.substring(1)}';
}
