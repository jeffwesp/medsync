import 'package:medsync/core/db/app_database.dart';

// ---------------------------------------------------------------------------
// Patient Summary Generator
// ---------------------------------------------------------------------------
//
// Generates a rule-based, templated natural-language summary of a patient's
// current health status.  Entirely local — no network call, no LLM.
//
// Example output:
//   "Female, 34 years old. Has diabetes, hypertension.
//    Last blood sugar was 210.0 mg/dL on 2 Aug 2026.
//    Blood pressure has been rising over the last 3 readings.
//    2 missed follow-up(s) detected."

/// Generate a plain-English summary for the patient identified by [patientId].
/// Returns an error message string if the patient is not found.
Future<String> generatePatientSummary(
  String patientId,
  AppDatabase db,
) async {
  // ── 1. Demographics ──────────────────────────────────────────────────────
  final patient = await db.patientsDao.getPatientById(patientId);
  if (patient == null) return 'Patient not found.';

  final gender = _capitalize(patient.gender ?? 'Unknown gender');
  final age = patient.age != null ? '${patient.age} years old' : 'age unknown';

  // Conditions
  final conditionsRaw = patient.existingConditions?.trim() ?? '';
  final conditionsPart = conditionsRaw.isNotEmpty
      ? 'Has $conditionsRaw.'
      : 'No known pre-existing conditions.';

  // ── 2. Vitals ────────────────────────────────────────────────────────────
  final allVitals = await db.vitalsDao.getVitalsForPatient(patientId);

  // Blood sugar — most recent reading with a non-null value.
  final bsVital =
      allVitals.where((v) => v.bloodSugar != null).firstOrNull;
  final bsPart = bsVital != null
      ? 'Last blood sugar was ${bsVital.bloodSugar!.toStringAsFixed(1)} mg/dL'
          ' on ${_formatDate(bsVital.recordedAt)}.'
      : 'No blood sugar readings recorded.';

  // BP trend — compare last 2–3 readings with non-null systolic values.
  final bpReadings = allVitals
      .where((v) => v.bloodPressureSystolic != null)
      .take(3)
      .toList();
  final bpTrendPart = _bpTrendPhrase(bpReadings);

  // ── 3. Missed follow-ups ─────────────────────────────────────────────────
  final visits = await db.visitsDao.getVisitsForPatient(patientId);
  final now = DateTime.now();

  // A follow-up is "missed" if its date is in the past and there is no
  // subsequent visit recorded after that date.
  int missedFollowUps = 0;
  for (final v in visits) {
    final followUp = v.followUpDate;
    if (followUp == null) continue;
    if (followUp.isBefore(now)) {
      // Check if any visit occurred after this follow-up date.
      final hasSubsequentVisit = visits.any(
        (sv) => sv.id != v.id && sv.visitDate.isAfter(followUp),
      );
      if (!hasSubsequentVisit) missedFollowUps++;
    }
  }
  final followUpPart = missedFollowUps > 0
      ? '$missedFollowUps missed follow-up(s) detected.'
      : 'No missed follow-ups.';

  // ── 4. Assemble ──────────────────────────────────────────────────────────
  return '$gender, $age. $conditionsPart $bsPart $bpTrendPart $followUpPart'
      .trim();
}

// ---------------------------------------------------------------------------
// BP trend helper
// ---------------------------------------------------------------------------

/// Compare the last 2–3 systolic BP readings (newest first) and return a
/// natural-language phrase like "Blood pressure has been rising …".
String _bpTrendPhrase(List<Vital> readings) {
  if (readings.isEmpty) return 'No blood pressure readings recorded.';
  if (readings.length == 1) {
    return 'Only one blood pressure reading recorded'
        ' (${readings.first.bloodPressureSystolic}/${readings.first.bloodPressureDiastolic} mmHg).';
  }

  // readings are newest-first (from getVitalsForPatient).
  final newest = readings.first.bloodPressureSystolic!;
  final oldest = readings.last.bloodPressureSystolic!;
  final count = readings.length;

  const threshold = 5; // mmHg delta considered "stable"
  final delta = newest - oldest;

  final trend = delta > threshold
      ? 'been rising'
      : delta < -threshold
          ? 'been falling'
          : 'remained stable';

  return 'Blood pressure has $trend over the last $count reading${count == 1 ? '' : 's'}.';
}

// ---------------------------------------------------------------------------
// Formatting helpers
// ---------------------------------------------------------------------------

String _formatDate(DateTime dt) {
  const months = [
    'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
    'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
  ];
  return '${dt.day} ${months[dt.month - 1]} ${dt.year}';
}

String _capitalize(String s) =>
    s.isEmpty ? s : '${s[0].toUpperCase()}${s.substring(1)}';
