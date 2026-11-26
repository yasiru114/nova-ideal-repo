import 'package:flutter/widgets.dart';

import '../../../core/formatters/colombo_time.dart';
import '../../../models/geo_point.dart';
import '../../../models/school.dart';
import '../../../models/student.dart';

/// What the child form is holding while the parent fills it in: the text
/// fields and the values picked from sheets and the map. It lives in the
/// view layer because it is made of text controllers; `toInput()` turns it
/// into the model the controller sends.
class ChildFormData {
  ChildFormData([Student? student])
    : name = TextEditingController(text: student?.fullName),
      grade = TextEditingController(text: student?.grade),
      address = TextEditingController(text: student?.pickupAddress),
      allergies = TextEditingController(text: student?.allergies),
      medicalNotes = TextEditingController(text: student?.medicalNotes),
      emergencyName = TextEditingController(
        text: student?.emergencyContactName,
      ),
      emergencyPhone = TextEditingController(
        text: student?.emergencyContactPhone,
      ),
      dateOfBirth = student?.dateOfBirth,
      school = student?.school,
      pickupPoint = student?.pickupPoint;

  final TextEditingController name;
  final TextEditingController grade;
  final TextEditingController address;
  final TextEditingController allergies;
  final TextEditingController medicalNotes;
  final TextEditingController emergencyName;
  final TextEditingController emergencyPhone;

  Day? dateOfBirth;
  School? school;
  GeoPoint? pickupPoint;

  /// People allowed to receive the child, collected in step 3 of "Add a
  /// child" and saved after the child has been created.
  final List<PickupPersonInput> pickupPeople = [];

  StudentInput toInput() => StudentInput(
    fullName: name.text,
    schoolId: school?.id,
    pickupAddress: address.text,
    pickupLatitude: pickupPoint?.latitude,
    pickupLongitude: pickupPoint?.longitude,
    dateOfBirth: dateOfBirth,
    grade: grade.text,
    allergies: allergies.text,
    medicalNotes: medicalNotes.text,
    emergencyContactName: emergencyName.text,
    emergencyContactPhone: emergencyPhone.text,
  );

  void dispose() {
    for (final controller in [
      name,
      grade,
      address,
      allergies,
      medicalNotes,
      emergencyName,
      emergencyPhone,
    ]) {
      controller.dispose();
    }
  }
}
