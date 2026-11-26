// Students page controller.

import { AssignmentModel, reassignmentCandidates } from '../models/AssignmentModel.js';
import { DriverModel } from '../models/DriverModel.js';
import { StudentModel, describeStudent, filterStudents, schoolsOf } from '../models/StudentModel.js';
import { createStudentsView, openEndAssignmentDialog, openReassignDialog, openStudentDrawer } from '../views/pages/StudentsView.js';
import { BaseController } from './BaseController.js';

export class StudentsController extends BaseController {
  start() {
    this.students = [];
    this.filters = { search: '', schoolId: '', assignment: '' };
    this.drawer = null;

    this.view = createStudentsView({
      events: {
        onFilter: (filters) => {
          this.filters = filters;
          this.render();
        },
        onOpen: (student) => this.router.navigate(`/students/${student.id}`),
      },
    });
    this.mount(this.view);
    this.loadStudents();
    this.followAddress();
  }

  onRouteChange({ params }) {
    this.params = params;
    this.followAddress();
  }

  /** "#/students/5" opens the drawer of student 5. */
  followAddress() {
    this.view.setSelected(this.params.id ?? null);
    this.followDetail(this.params.id, () => this.router.navigate('/students'), (id, onClose) => this.openStudent(id, onClose));
  }

  loadStudents({ quiet = false } = {}) {
    return this.load(
      this.view.region,
      () => StudentModel.list(),
      (students) => {
        this.students = students;
        this.view.setSchools(schoolsOf(students));
        this.render();
      },
      { quiet },
    );
  }

  render() {
    if (!this.isReady(this.view.region)) {
      return; // the list is loading or showing an error
    }
    this.view.showStudents(filterStudents(this.students, this.filters).map(describeStudent), this.students.length);
    this.view.setSelected(this.params.id ?? null);
  }

  openStudent(id, onClose) {
    this.drawer = openStudentDrawer({
      onClose,
      events: {
        onReassign: (student) => this.reassign(student),
        onEnd: (student) => this.endAssignment(student),
      },
    });
    this.loadStudent(id);
    return this.drawer;
  }

  loadStudent(id, { quiet = false } = {}) {
    const { drawer } = this;
    return this.load(drawer.region, () => StudentModel.get(id), (student) => drawer.showStudent(describeStudent(student)), { quiet });
  }

  /** Reloads the list and the open drawer after an assignment changed. */
  reloadAfterChange(studentId) {
    this.loadStudents({ quiet: true });
    if (this.detailId !== null && String(this.detailId) === String(studentId)) {
      this.loadStudent(studentId, { quiet: true });
    }
  }

  async reassign(student) {
    let drivers = [];
    const loaded = await this.perform(async () => {
      drivers = await DriverModel.list('APPROVED');
    });
    if (!loaded || this.disposed) {
      return;
    }
    const candidates = reassignmentCandidates(drivers, student);
    openReassignDialog({
      student,
      candidates,
      onConfirm: (values, dialog) =>
        this.perform(() => AssignmentModel.reassign({ studentId: student.id, newDriverId: values.newDriverId, reason: values.reason }), {
          form: dialog,
          success: (assignment) => `${student.fullName} now rides with ${assignment.driverName}. The change is in the audit trail.`,
          onSuccess: () => this.reloadAfterChange(student.id),
          onConflict: () => this.reloadAfterChange(student.id),
        }),
    });
  }

  endAssignment(student) {
    openEndAssignmentDialog({
      student,
      onConfirm: (values, dialog) =>
        this.perform(() => AssignmentModel.end(student.assignment.assignmentId, values.reason), {
          form: dialog,
          success: `${student.fullName}'s assignment has ended.`,
          onSuccess: () => this.reloadAfterChange(student.id),
          onConflict: () => this.reloadAfterChange(student.id),
        }),
    });
  }
}
