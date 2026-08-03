// ignore_for_file: avoid_print
/// Dev-only helper — seeds 3 backdated visits and 4 vitals readings
/// for a given patient, spread across ~3 months.
///
/// Call this once from a debug button or the Flutter console during development.
/// Remove or gate behind a flag before production release.
library;

import 'package:drift/drift.dart';
import 'package:medsync/core/db/app_database.dart';
import 'package:uuid/uuid.dart';

const _uuid = Uuid();

Future<void> seedTestVisitsAndVitals(
  AppDatabase db,
  String patientId,
) async {
  final now = DateTime.now();

  // ── 3 Visits across ~3 months ──────────────────────────────────────────────

  final visits = [
    VisitsCompanion.insert(
      id: _uuid.v4(),
      patientId: patientId,
      visitDate: now.subtract(const Duration(days: 90)),
      reason: const Value('Routine antenatal check'),
      symptoms: const Value('Mild nausea, fatigue'),
      diagnosis: const Value('Normal pregnancy progression'),
      prescriptionNotes: const Value('Iron + Folic Acid tablets, 1 OD'),
      notes: const Value('BP slightly elevated — monitor closely'),
      followUpDate: Value(now.subtract(const Duration(days: 60))),
      createdAt: now,
      updatedAt: now,
    ),
    VisitsCompanion.insert(
      id: _uuid.v4(),
      patientId: patientId,
      visitDate: now.subtract(const Duration(days: 55)),
      reason: const Value('Follow-up visit'),
      symptoms: const Value('Headache, swelling in ankles'),
      diagnosis: const Value('Mild gestational hypertension'),
      prescriptionNotes: const Value('Rest, reduce salt; re-check in 2 weeks'),
      notes: const Value('Referred to PHC for ultrasound'),
      followUpDate: Value(now.subtract(const Duration(days: 30))),
      createdAt: now,
      updatedAt: now,
    ),
    VisitsCompanion.insert(
      id: _uuid.v4(),
      patientId: patientId,
      visitDate: now.subtract(const Duration(days: 10)),
      reason: const Value('Post-delivery check'),
      symptoms: const Value('None significant'),
      diagnosis: const Value('Normal postpartum recovery'),
      prescriptionNotes: const Value('Paracetamol 500mg SOS, Vitamin D3 supplement'),
      notes: const Value('Baby latching well; immunisation schedule provided'),
      followUpDate: const Value(null),
      createdAt: now,
      updatedAt: now,
    ),
  ];

  // ── 4 Vitals across ~3 months ──────────────────────────────────────────────

  final vitals = [
    _makeVitals(
      patientId: patientId,
      recordedAt: now.subtract(const Duration(days: 90)),
      systolic: 130,
      diastolic: 85,
      pulse: 88,
      weight: 62.0,
      height: 158.0,
      spo2: 98,
    ),
    _makeVitals(
      patientId: patientId,
      recordedAt: now.subtract(const Duration(days: 60)),
      systolic: 138,
      diastolic: 92,
      pulse: 92,
      weight: 64.5,
      height: 158.0,
      spo2: 97,
      bloodSugar: 105.0,
    ),
    _makeVitals(
      patientId: patientId,
      recordedAt: now.subtract(const Duration(days: 30)),
      systolic: 126,
      diastolic: 82,
      pulse: 84,
      weight: 63.0,
      height: 158.0,
      spo2: 99,
      bloodSugar: 98.0,
    ),
    _makeVitals(
      patientId: patientId,
      recordedAt: now.subtract(const Duration(days: 5)),
      systolic: 118,
      diastolic: 76,
      pulse: 78,
      weight: 60.0,
      height: 158.0,
      spo2: 99,
      bloodSugar: 92.0,
    ),
  ];

  for (final v in visits) {
    await db.visitsDao.insertVisit(v);
    print('[seed] Inserted visit: ${v.reason.value}');
  }

  for (final v in vitals) {
    await db.vitalsDao.insertVitals(v);
    print('[seed] Inserted vitals: BP ${v.bloodPressureSystolic.value}/${v.bloodPressureDiastolic.value}');
  }

  print('[seed] ✅ Seeded 3 visits + 4 vitals for patient $patientId');
}

VitalsCompanion _makeVitals({
  required String patientId,
  required DateTime recordedAt,
  required int systolic,
  required int diastolic,
  required int pulse,
  required double weight,
  required double height,
  required int spo2,
  double? bloodSugar,
}) {
  final hm = height / 100;
  final bmi = weight / (hm * hm);
  final now = DateTime.now();
  return VitalsCompanion.insert(
    id: _uuid.v4(),
    patientId: patientId,
    visitId: const Value(null),
    recordedAt: recordedAt,
    bloodPressureSystolic: Value(systolic),
    bloodPressureDiastolic: Value(diastolic),
    pulse: Value(pulse),
    weightKg: Value(weight),
    heightCm: Value(height),
    bmi: Value(double.parse(bmi.toStringAsFixed(1))),
    oxygenSaturation: Value(spo2),
    bloodSugar: Value(bloodSugar),
    createdAt: now,
  );
}
