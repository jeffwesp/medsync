// ignore_for_file: avoid_print
/// Demo dataset — 5 carefully crafted patients for the live demo.
///
/// Patients:
///   1. Priya Sharma — rising BP → HIGH-RISK (systolic 192 latest)
///   2. Rajesh Kumar — diabetic, blood sugar 270 → HIGH-RISK
///   3. Anjali Devi  — pregnant, normal readings (antenatal care)
///   4. Mohan Lal    — elderly, controlled hypertension, 3 visits
///   5. Sunita Bai   — has OCR'd lab report data stored
///
/// Each patient: 3 visits + 3-4 vitals readings showing clear trends.
/// Patients 1 & 2 trip the high-risk threshold defined in the AI assistant.
///
/// Call [seedDemoData] once via the "Load Demo Data" debug button on the
/// home screen. Safe to re-run — rows use insertOrIgnore so duplicates
/// are silently skipped.
library;

import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:medsync/core/db/app_database.dart';
import 'package:uuid/uuid.dart';

const _uuid = Uuid();

Future<void> seedDemoData(AppDatabase db) async {
  final now = DateTime.now();

  // ── 1. Priya Sharma — rising BP, HIGH-RISK ──────────────────────────────
  final priyaId = 'demo-priya-sharma-001';
  await db.patientsDao.insertPatientRaw(
    _makePatient(
      id: priyaId,
      name: 'Priya Sharma',
      age: 35,
      gender: 'Female',
      phone: '9876543210',
      village: 'Rajpur',
      existingConditions: 'Hypertension',
      pregnancyStatus: 'Not Pregnant',
    ),
  );
  await _insertVisitsRaw(db, [
    _visit(priyaId, now, 90, 'Routine check', 'Mild headache', 'Borderline hypertension', 'Amlodipine 5mg OD'),
    _visit(priyaId, now, 50, 'Follow-up BP', 'Persistent headache, blurry vision', 'Stage 2 hypertension', 'Amlodipine 5mg + Telmisartan 40mg'),
    _visit(priyaId, now, 10, 'Emergency visit', 'Severe headache, nausea', 'Hypertensive urgency — BP 192/118', 'Referred to PHC immediately'),
  ]);
  await _insertVitalsRaw(db, [
    _vitals(priyaId, now, 90, systolic: 148, diastolic: 92, pulse: 86, weight: 68.0, height: 162.0, spo2: 97),
    _vitals(priyaId, now, 50, systolic: 165, diastolic: 105, pulse: 90, weight: 69.0, height: 162.0, spo2: 96),
    _vitals(priyaId, now, 20, systolic: 180, diastolic: 112, pulse: 96, weight: 69.5, height: 162.0, spo2: 95),
    _vitals(priyaId, now, 10, systolic: 192, diastolic: 118, pulse: 100, weight: 70.0, height: 162.0, spo2: 94),
  ]);

  // ── 2. Rajesh Kumar — diabetic, blood sugar trending up, HIGH-RISK ───────
  final rajeshId = 'demo-rajesh-kumar-002';
  await db.patientsDao.insertPatientRaw(
    _makePatient(
      id: rajeshId,
      name: 'Rajesh Kumar',
      age: 52,
      gender: 'Male',
      phone: '9988776655',
      village: 'Nandgaon',
      existingConditions: 'Diabetes, Hypertension',
    ),
  );
  await _insertVisitsRaw(db, [
    _visit(rajeshId, now, 120, 'Diabetes review', 'Increased thirst, fatigue', 'Uncontrolled DM Type 2', 'Metformin 500mg BD + dietary counselling'),
    _visit(rajeshId, now, 60, 'Follow-up', 'Polyuria, weight loss', 'Poor glycaemic control', 'Glimepiride added 1mg OD'),
    _visit(rajeshId, now, 15, 'Urgent review', 'Blurred vision, tingling feet', 'DM with neuropathy signs', 'Referred to district hospital'),
  ]);
  await _insertVitalsRaw(db, [
    _vitals(rajeshId, now, 120, systolic: 142, diastolic: 88, pulse: 80, weight: 78.0, height: 170.0, spo2: 97, bloodSugar: 185.0),
    _vitals(rajeshId, now, 60, systolic: 150, diastolic: 95, pulse: 84, weight: 76.0, height: 170.0, spo2: 97, bloodSugar: 240.0),
    _vitals(rajeshId, now, 15, systolic: 155, diastolic: 98, pulse: 88, weight: 74.5, height: 170.0, spo2: 96, bloodSugar: 270.0),
  ]);

  // ── 3. Anjali Devi — pregnant, normal readings ───────────────────────────
  final anjaliId = 'demo-anjali-devi-003';
  await db.patientsDao.insertPatientRaw(
    _makePatient(
      id: anjaliId,
      name: 'Anjali Devi',
      age: 28,
      gender: 'Female',
      phone: '8765432109',
      village: 'Chandpur',
      existingConditions: null,
      pregnancyStatus: 'Pregnant',
    ),
  );
  await _insertVisitsRaw(db, [
    _visit(anjaliId, now, 90, 'Antenatal check 1st trimester', 'Mild nausea', 'Normal pregnancy', 'Iron + Folic Acid tablets'),
    _visit(anjaliId, now, 45, 'Antenatal check 2nd trimester', 'Back pain', 'Normal fetal development', 'Calcium supplement added'),
    _visit(anjaliId, now, 7, 'Antenatal check 3rd trimester', 'Ankle swelling', 'Term pregnancy — normal BP', 'Rest; hospital delivery advised'),
  ]);
  await _insertVitalsRaw(db, [
    _vitals(anjaliId, now, 90, systolic: 110, diastolic: 70, pulse: 80, weight: 54.0, height: 155.0, spo2: 99),
    _vitals(anjaliId, now, 45, systolic: 115, diastolic: 72, pulse: 82, weight: 62.0, height: 155.0, spo2: 99),
    _vitals(anjaliId, now, 7, systolic: 118, diastolic: 75, pulse: 84, weight: 68.0, height: 155.0, spo2: 98),
  ]);

  // ── 4. Mohan Lal — elderly, controlled hypertension ─────────────────────
  final mohanId = 'demo-mohan-lal-004';
  await db.patientsDao.insertPatientRaw(
    _makePatient(
      id: mohanId,
      name: 'Mohan Lal',
      age: 67,
      gender: 'Male',
      phone: '7654321098',
      village: 'Bhimpur',
      existingConditions: 'Hypertension, Arthritis',
    ),
  );
  await _insertVisitsRaw(db, [
    _visit(mohanId, now, 180, 'BP monitoring', 'Joint pain', 'Controlled hypertension', 'Continue Telmisartan 80mg; Diclofenac SOS'),
    _visit(mohanId, now, 90, 'Follow-up', 'Mild dizziness', 'Orthostatic hypotension?', 'Dose review — reduce to 40mg'),
    _visit(mohanId, now, 30, 'Routine check', 'None significant', 'BP within target range', 'Maintain current regimen'),
  ]);
  await _insertVitalsRaw(db, [
    _vitals(mohanId, now, 180, systolic: 162, diastolic: 98, pulse: 74, weight: 72.0, height: 168.0, spo2: 96),
    _vitals(mohanId, now, 90, systolic: 145, diastolic: 90, pulse: 72, weight: 71.5, height: 168.0, spo2: 97),
    _vitals(mohanId, now, 30, systolic: 135, diastolic: 84, pulse: 70, weight: 71.0, height: 168.0, spo2: 97),
  ]);

  // ── 5. Sunita Bai — has OCR'd lab report ────────────────────────────────
  final sunitaId = 'demo-sunita-bai-005';
  await db.patientsDao.insertPatientRaw(
    _makePatient(
      id: sunitaId,
      name: 'Sunita Bai',
      age: 40,
      gender: 'Female',
      phone: '6543210987',
      village: 'Gorakhpur',
      existingConditions: 'Anaemia',
    ),
  );
  await _insertVisitsRaw(db, [
    _visit(sunitaId, now, 60, 'Anaemia evaluation', 'Fatigue, pallor', 'Iron deficiency anaemia', 'Ferrous sulphate 200mg BD x 3 months'),
    _visit(sunitaId, now, 20, 'Follow-up', 'Improved energy', 'Anaemia improving (Hb 10.8)', 'Continue iron supplements'),
  ]);
  await _insertVitalsRaw(db, [
    _vitals(sunitaId, now, 60, systolic: 105, diastolic: 68, pulse: 94, weight: 52.0, height: 158.0, spo2: 97),
    _vitals(sunitaId, now, 20, systolic: 110, diastolic: 70, pulse: 88, weight: 53.0, height: 158.0, spo2: 98),
  ]);
  // Seed the OCR'd lab report document entry.
  final docId = 'demo-sunita-lab-doc-001';
  final labFields = jsonEncode({
    'Hemoglobin': '8.4',
    'RBC': '3.2',
    'WBC': '6800',
    'Platelets': '180000',
    'MCV': '68',
    'MCH': '22',
    'MCHC': '28',
  });
  await db.documentsDao.insertDocumentRaw(
    DocumentsCompanion.insert(
      id: docId,
      patientId: sunitaId,
      documentType: 'lab_report',
      localFilePath: '/demo/sunita_cbc_report.jpg', // placeholder path
      ocrRawText: const Value(
        'COMPLETE BLOOD COUNT\n'
        'Hemoglobin: 8.4 g/dL\n'
        'RBC: 3.2 million/μL\n'
        'WBC: 6800 /μL\n'
        'Platelets: 180000 /μL\n'
        'MCV: 68 fL\n'
        'MCH: 22 pg\n'
        'MCHC: 28 g/dL\n',
      ),
      ocrExtractedFields: Value(labFields),
      capturedAt: now.subtract(const Duration(days: 60)),
      createdAt: now.subtract(const Duration(days: 60)),
    ),
  );

  print('[demo] ✅ Demo data seeded: 5 patients, visits, vitals, 1 lab report');
}

// ---------------------------------------------------------------------------
// Helpers
// ---------------------------------------------------------------------------

PatientsCompanion _makePatient({
  required String id,
  required String name,
  required int age,
  required String gender,
  required String phone,
  required String village,
  String? existingConditions,
  String? pregnancyStatus,
}) {
  final now = DateTime.now();
  return PatientsCompanion.insert(
    id: id,
    name: name,
    age: Value(age),
    gender: Value(gender),
    phone: Value(phone),
    village: Value(village),
    existingConditions: Value(existingConditions),
    pregnancyStatus: Value(pregnancyStatus),
    createdAt: now,
    updatedAt: now,
  );
}

VisitsCompanion _visit(
  String patientId,
  DateTime now,
  int daysAgo,
  String reason,
  String symptoms,
  String diagnosis,
  String prescription,
) {
  final visitDate = now.subtract(Duration(days: daysAgo));
  return VisitsCompanion.insert(
    id: _uuid.v4(),
    patientId: patientId,
    visitDate: visitDate,
    reason: Value(reason),
    symptoms: Value(symptoms),
    diagnosis: Value(diagnosis),
    prescriptionNotes: Value(prescription),
    createdAt: now,
    updatedAt: now,
  );
}

VitalsCompanion _vitals(
  String patientId,
  DateTime now,
  int daysAgo, {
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
  return VitalsCompanion.insert(
    id: _uuid.v4(),
    patientId: patientId,
    recordedAt: now.subtract(Duration(days: daysAgo)),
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

Future<void> _insertVisitsRaw(AppDatabase db, List<VisitsCompanion> visits) async {
  for (final v in visits) {
    await db.visitsDao.insertVisitRaw(v);
  }
}

Future<void> _insertVitalsRaw(AppDatabase db, List<VitalsCompanion> vitals) async {
  for (final v in vitals) {
    await db.vitalsDao.insertVitalsRaw(v);
  }
}
