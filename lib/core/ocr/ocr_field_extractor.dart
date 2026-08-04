/// Regex-based lab field extractor.
///
/// Scans [rawText] for known haematology / biochemistry label patterns and
/// extracts the numeric (or short alphanumeric) value that follows each label.
///
/// Returns a Map&lt;String, String&gt; of `fieldName → value` pairs if any
/// patterns match, or `null` if nothing is found (caller may then leave
/// `ocrExtractedFields` null).
///
/// All matching is **case-insensitive** and tolerates common OCR separator
/// variants (colon, dash, equals, or just whitespace).
///
/// Example inputs handled:
///   "Hb: 11.2"
///   "Hb - 11.2 g/dL"
///   "Hemoglobin 11.2"
///   "WBC: 6,500"
///   "Platelets = 1.8 lakh"
library;

/// Canonical label groups. Each entry maps a display name to a list of
/// regex alternatives that ML Kit might read for that field.
const _labelGroups = <String, List<String>>{
  'Hemoglobin': ['hemoglobin', 'haemoglobin', r'hb', r'hgb'],
  'RBC': [r'rbc', r'red blood cell(?:s)?', r'red cell(?:s)?'],
  'WBC': [r'wbc', r'white blood cell(?:s)?', r'white cell(?:s)?', r'tbc'],
  'Platelets': [r'platelets?', r'plt', r'thrombocytes?'],
  'Hematocrit': [r'hematocrit', r'haematocrit', r'hct', r'pcv'],
  'MCV': [r'mcv'],
  'MCH': [r'mch(?!c)'],
  'MCHC': [r'mchc'],
  'Neutrophils': [r'neutrophils?', r'neut(?:s)?', r'pmn'],
  'Lymphocytes': [r'lymphocytes?', r'lymphs?'],
  'Monocytes': [r'monocytes?', r'mono(?:s)?'],
  'Eosinophils': [r'eosinophils?', r'eos'],
  'Basophils': [r'basophils?', r'baso(?:s)?'],
  'Blood Sugar': [
    r'blood sugar',
    r'blood glucose',
    r'fbs',
    r'ppbs',
    r'rbs',
    r'glucose',
    r'bg',
  ],
  'HbA1c': [r'hba1c', r'hb a1c', r'a1c', r'glycated haemoglobin'],
  'Creatinine': [r'creatinine', r'creat'],
  'Urea': [r'urea', r'bun', r'blood urea nitrogen'],
  'Uric Acid': [r'uric acid'],
  'Sodium': [r'sodium', r'na\+?'],
  'Potassium': [r'potassium', r'k\+?'],
  'Chloride': [r'chloride', r'cl-?'],
  'Total Bilirubin': [r'total bilirubin', r't\.?bil(?:irubin)?'],
  'Direct Bilirubin': [r'direct bilirubin', r'd\.?bil(?:irubin)?'],
  'SGOT': [r'sgot', r'ast'],
  'SGPT': [r'sgpt', r'alt'],
  'Alkaline Phosphatase': [r'alkaline phosphatase', r'alp', r'alk\.? phos'],
  'Total Protein': [r'total protein', r'tp'],
  'Albumin': [r'albumin', r'alb'],
  'Globulin': [r'globulin', r'glob'],
  'Cholesterol': [r'cholesterol', r'chol'],
  'Triglycerides': [r'triglycerides?', r'tg'],
  'HDL': [r'hdl'],
  'LDL': [r'ldl'],
  'VLDL': [r'vldl'],
  'TSH': [r'tsh', r'thyroid stimulating hormone'],
  'T3': [r'\bT3\b', r'triiodothyronine'],
  'T4': [r'\bT4\b', r'thyroxine'],
  'Vitamin D': [r'vitamin d', r'vit\.? d', r'25-oh'],
  'Vitamin B12': [r'vitamin b12', r'vit\.? b12', r'b-?12', r'cobalamin'],
  'Iron': [r'\biron\b', r'serum iron'],
  'TIBC': [r'tibc', r'total iron binding'],
  'Ferritin': [r'ferritin'],
};

/// Separator pattern: colon, dash, equals, or just whitespace (greedy).
const _sep = r'[\s:=\-]+';

/// Value pattern: digits with optional comma separators and decimal point,
/// optionally followed by short unit suffix (e.g. "g/dL", "mg/dL", "lakh",
/// "×10³", "10^3").
const _val = r'(\d[\d,\.]*(?:\s*(?:×|x|X)?\s*10\s*[\^³]?\s*\d+)?)';

/// Optional unit suffix that we don't capture but allow before end-of-match.
const _unit = r'(?:\s*[a-zA-Z/%μ³×·]+[^\S\r\n]*)?';

/// Extract known lab fields from [rawText].
///
/// Returns a map of canonical field name → extracted value, or `null` if
/// nothing matches.
Map<String, String>? extractLabFields(String rawText) {
  final result = <String, String>{};

  for (final entry in _labelGroups.entries) {
    final displayName = entry.key;
    final alts = entry.value;

    // Build alternation of all label alternatives for this field.
    final labelPattern = alts.join('|');
    final pattern = RegExp(
      '(?:$labelPattern)$_sep$_val$_unit',
      caseSensitive: false,
      multiLine: true,
    );

    final match = pattern.firstMatch(rawText);
    if (match != null) {
      // group(1) is the captured numeric value.
      final raw = match.group(1);
      if (raw != null && raw.isNotEmpty) {
        // Normalise: remove spaces inside numbers, keep commas/dots.
        result[displayName] = raw.replaceAll(RegExp(r'\s+'), '');
      }
    }
  }

  return result.isEmpty ? null : result;
}
