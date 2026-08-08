// ignore_for_file: avoid_print
/// Large dataset seed script for performance testing.
///
/// Inserts 75 patients with 4–5 visits each (~330 visits total) spread
/// across 6 months, plus 1–2 vitals readings per visit.  The patients have
/// realistic Indian names and are spread across 12 villages.
///
/// Uses [insertOrIgnore] so the function is safe to re-run.
library;

import 'package:drift/drift.dart';
import 'package:medsync/core/db/app_database.dart';
import 'package:uuid/uuid.dart';

const _uuid = Uuid();

/// Villages used in the dataset.
const _villages = [
  'Rampur', 'Sitapur', 'Chandpur', 'Bhimpur', 'Nandgaon',
  'Rajpur', 'Gorakhpur', 'Sultanpur', 'Allahabad', 'Varanasi',
  'Mirzapur', 'Jaunpur',
];

/// Common conditions seeded across patients.
const _conditions = [
  null,
  'Hypertension',
  'Diabetes',
  'Anaemia',
  'Hypertension, Diabetes',
  'Asthma',
  'Arthritis',
  'Thyroid disorder',
];

/// Male names.
const _maleNames = [
  'Ramesh Kumar', 'Suresh Lal', 'Mohan Singh', 'Rajesh Prasad',
  'Vinod Sharma', 'Anil Gupta', 'Sunil Yadav', 'Deepak Mishra',
  'Santosh Tiwari', 'Raju Patel', 'Sanjay Verma', 'Manoj Dubey',
  'Pramod Tripathi', 'Ashok Shukla', 'Vivek Srivastava',
  'Krishnan Nair', 'Ganesh Rao', 'Harish Joshi', 'Mahesh Pandey',
  'Rakesh Chaudhary', 'Dinesh Awasthi', 'Pradeep Dwivedi',
  'Naveen Bajpai', 'Lokesh Pathak', 'Umesh Bajaj',
];

/// Female names.
const _femaleNames = [
  'Sunita Devi', 'Meena Kumari', 'Rekha Sharma', 'Anita Singh',
  'Kavita Yadav', 'Poonam Gupta', 'Sushila Mishra', 'Radha Devi',
  'Lalita Shukla', 'Savitri Tiwari', 'Geeta Verma', 'Usha Pandey',
  'Kamla Devi', 'Sarita Tripathi', 'Vandana Rao', 'Priya Jha',
  'Neha Chaudhary', 'Renu Bajpai', 'Mala Srivastava', 'Pooja Pathak',
  'Pushpa Awasthi', 'Sheela Dixit', 'Rani Maurya',
  'Anjana Chauhan', 'Nirmala Bajaj',
];

/// Reasons for visits.
const _visitReasons = [
  'Routine check-up',
  'Fever and body ache',
  'BP monitoring',
  'Blood sugar review',
  'Follow-up visit',
  'Antenatal check',
  'Vaccination',
  'Cough and cold',
  'Stomach pain',
  'Chest discomfort',
];

const _diagnoses = [
  'Normal examination',
  'Viral fever — symptomatic',
  'Controlled hypertension',
  'Uncontrolled blood sugar',
  'Stable chronic condition',
  'Normal antenatal development',
  'Vaccination administered',
  'Upper respiratory tract infection',
  'Gastritis',
  'Musculoskeletal pain',
];

const _prescriptions = [
  'Paracetamol 500mg TDS × 3 days',
  'Amlodipine 5mg OD; lifestyle advice',
  'Metformin 500mg BD; diet control',
  'Continue current medications',
  'Iron + Folic Acid supplements',
  'Amoxicillin 500mg TDS × 5 days',
  'Omeprazole 20mg BD; bland diet',
  'Diclofenac 50mg SOS; rest',
  'Salbutamol inhaler 2 puffs PRN',
  'T. Thyroxine 50mcg OD; review in 6 weeks',
];

Future<void> seedLargeDataset(AppDatabase db) async {
  final now = DateTime.now();
  int patientCount = 0;
  int visitCount = 0;
  int vitalsCount = 0;

  // Generate 75 patients: 25 male, 25 female, then alternating.
  for (int i = 0; i < 75; i++) {
    final isMale = i % 2 == 0;
    final nameList = isMale ? _maleNames : _femaleNames;
    final name = nameList[i % nameList.length];
    final gender = isMale ? 'Male' : 'Female';
    final age = 18 + (i * 7) % 67; // ages 18–84
    final phone = '9${(100000000 + i * 1234567) % 900000000}';
    final village = _villages[i % _villages.length];
    final condition = _conditions[i % _conditions.length];
    final patientId = 'perf-patient-${i.toString().padLeft(3, '0')}';

    await db.into(db.patients).insert(
          PatientsCompanion.insert(
            id: patientId,
            name: name,
            age: Value(age),
            gender: Value(gender),
            phone: Value(phone),
            village: Value(village),
            existingConditions: Value(condition),
            createdAt: now.subtract(Duration(days: 180 - i)),
            updatedAt: now.subtract(Duration(days: 180 - i)),
          ),
          mode: InsertMode.insertOrIgnore,
        );
    patientCount++;

    // 4–5 visits per patient.
    final numVisits = 4 + (i % 2);
    for (int v = 0; v < numVisits; v++) {
      final daysAgo = 180 - v * 30 - (i % 10);
      final reasonIdx = (i + v) % _visitReasons.length;
      final visitId = _uuid.v4();
      await db.visitsDao.insertVisitRaw(
        VisitsCompanion.insert(
          id: visitId,
          patientId: patientId,
          visitDate: now.subtract(Duration(days: daysAgo)),
          reason: Value(_visitReasons[reasonIdx]),
          diagnosis: Value(_diagnoses[reasonIdx]),
          prescriptionNotes: Value(_prescriptions[reasonIdx]),
          createdAt: now,
          updatedAt: now,
        ),
      );
      visitCount++;

      // 1 vitals reading per visit.
      final systolic = 110 + (i * 3 + v * 5) % 80; // 110–190
      final diastolic = 70 + (i * 2 + v * 3) % 40;
      final pulse = 65 + (i + v * 4) % 30;
      final weight = 45.0 + (i * 0.5 + v * 0.3) % 45;
      final height = 150.0 + (i % 30).toDouble();
      final hm = height / 100;
      final bmi = weight / (hm * hm);

      await db.vitalsDao.insertVitalsRaw(
        VitalsCompanion.insert(
          id: _uuid.v4(),
          patientId: patientId,
          visitId: Value(visitId),
          recordedAt: now.subtract(Duration(days: daysAgo)),
          bloodPressureSystolic: Value(systolic),
          bloodPressureDiastolic: Value(diastolic),
          pulse: Value(pulse),
          weightKg: Value(double.parse(weight.toStringAsFixed(1))),
          heightCm: Value(height),
          bmi: Value(double.parse(bmi.toStringAsFixed(1))),
          oxygenSaturation: Value(95 + (i + v) % 5),
          bloodSugar: condition != null && condition.contains('Diabetes')
              ? Value(150.0 + (v * 20).toDouble())
              : const Value(null),
          createdAt: now,
        ),
      );
      vitalsCount++;
    }
  }

  print('[seed] ✅ Large dataset: $patientCount patients, $visitCount visits, $vitalsCount vitals');
}
