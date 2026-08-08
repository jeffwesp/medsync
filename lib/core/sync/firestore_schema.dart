// =============================================================================
// Firestore Schema — Single Source of Truth
// =============================================================================
//
// This file documents the 1-to-1 mapping between local Drift table columns
// and Firestore document fields.  NO runtime logic lives here — it is a
// reference so both the sync worker and future readers agree on field names.
//
// KEY DESIGN DECISIONS
// --------------------
//  • Each top-level Firestore collection shares the same UUID primary key as
//    the matching local SQLite row, making local ↔ remote identity trivial.
//  • All datetime values are stored as Firestore Timestamps (not strings) so
//    the server can compare them server-side for last-write-wins logic.
//  • The `updatedAt` field is the authoritative conflict-resolution timestamp.
//
// =============================================================================
//
// COLLECTION: patients
// --------------------
//  Field                  | Firestore type  | Drift column
//  -----------------------|-----------------|-------------------------
//  id                     | String          | Patients.id
//  name                   | String          | Patients.name
//  age                    | Number (int)    | Patients.age
//  gender                 | String          | Patients.gender
//  dateOfBirth            | Timestamp       | Patients.dateOfBirth
//  phone                  | String          | Patients.phone
//  aadhaar                | String          | Patients.aadhaar
//  address                | String          | Patients.address
//  village                | String          | Patients.village
//  bloodGroup             | String          | Patients.bloodGroup
//  allergies              | String          | Patients.allergies
//  existingConditions     | String          | Patients.existingConditions
//  emergencyContactName   | String          | Patients.emergencyContactName
//  emergencyContactPhone  | String          | Patients.emergencyContactPhone
//  pregnancyStatus        | String          | Patients.pregnancyStatus
//  hasDisability          | Boolean         | Patients.hasDisability
//  insuranceInfo          | String          | Patients.insuranceInfo
//  createdAt              | Timestamp       | Patients.createdAt
//  updatedAt              | Timestamp       | Patients.updatedAt   ← conflict key
//
// =============================================================================
//
// COLLECTION: visits
// ------------------
//  Field              | Firestore type  | Drift column
//  -------------------|-----------------|-------------------------
//  id                 | String          | Visits.id
//  patientId          | String          | Visits.patientId
//  visitDate          | Timestamp       | Visits.visitDate
//  reason             | String          | Visits.reason
//  attendedBy         | String          | Visits.attendedBy
//  symptoms           | String          | Visits.symptoms
//  diagnosis          | String          | Visits.diagnosis
//  prescriptionNotes  | String          | Visits.prescriptionNotes
//  notes              | String          | Visits.notes
//  followUpDate       | Timestamp       | Visits.followUpDate
//  createdAt          | Timestamp       | Visits.createdAt
//  updatedAt          | Timestamp       | Visits.updatedAt   ← conflict key
//
// =============================================================================
//
// COLLECTION: vitals
// ------------------
//  Field                    | Firestore type  | Drift column
//  -------------------------|-----------------|-------------------------
//  id                       | String          | Vitals.id
//  patientId                | String          | Vitals.patientId
//  visitId                  | String          | Vitals.visitId
//  recordedAt               | Timestamp       | Vitals.recordedAt
//  temperature              | Number (double) | Vitals.temperature
//  pulse                    | Number (int)    | Vitals.pulse
//  respirationRate          | Number (int)    | Vitals.respirationRate
//  bloodPressureSystolic    | Number (int)    | Vitals.bloodPressureSystolic
//  bloodPressureDiastolic   | Number (int)    | Vitals.bloodPressureDiastolic
//  oxygenSaturation         | Number (int)    | Vitals.oxygenSaturation
//  heightCm                 | Number (double) | Vitals.heightCm
//  weightKg                 | Number (double) | Vitals.weightKg
//  bmi                      | Number (double) | Vitals.bmi
//  bloodSugar               | Number (double) | Vitals.bloodSugar
//  createdAt                | Timestamp       | Vitals.createdAt
//  updatedAt                | Timestamp       | (set to createdAt on insert — vitals are immutable)
//
// =============================================================================
//
// COLLECTION: documents
// ---------------------
//  Field               | Firestore type  | Drift column
//  --------------------|-----------------|----------------------------------
//  id                  | String          | Documents.id
//  patientId           | String          | Documents.patientId
//  visitId             | String          | Documents.visitId
//  documentType        | String          | Documents.documentType
//  localFilePath       | String          | Documents.localFilePath  (device-local; kept for reference)
//  storageUrl          | String          | — (populated by sync worker after upload)
//  ocrRawText          | String          | Documents.ocrRawText
//  ocrExtractedFields  | String (JSON)   | Documents.ocrExtractedFields
//  capturedAt          | Timestamp       | Documents.capturedAt
//  createdAt           | Timestamp       | Documents.createdAt
//  updatedAt           | Timestamp       | (set to createdAt on insert)
//
// Storage path convention:
//   documents/{patientId}/{documentId}.{extension}
//
// =============================================================================

// ignore_for_file: unused_element
