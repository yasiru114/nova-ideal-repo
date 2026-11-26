// Assignments page controller: active assignments and the audit trail.

import { AssignmentModel, describeAssignment, filterAssignments, filterAudits } from '../models/AssignmentModel.js';
import { createAssignmentsView } from '../views/pages/AssignmentsView.js';
import { BaseController } from './BaseController.js';

const TABS = ['active', 'audit'];

export class AssignmentsController extends BaseController {
  start() {
    this.assignments = [];
    this.audits = [];
    this.search = { assignments: '', audits: '' };
    this.loadedTabs = new Set();

    this.view = createAssignmentsView({
      tab: this.currentTab(),
      events: {
        onTabChange: (tab) => this.router.navigate('/assignments', { query: { tab: tab === 'active' ? null : tab } }),
        onSearchAssignments: (text) => {
          this.search.assignments = text;
          this.renderAssignments();
        },
        onSearchAudits: (text) => {
          this.search.audits = text;
          this.renderAudits();
        },
        onOpenStudent: (studentId) => this.router.navigate(`/students/${studentId}`),
      },
    });
    this.mount(this.view);
    this.followAddress();
  }

  onRouteChange({ query }) {
    this.query = query;
    this.followAddress();
  }

  currentTab() {
    return TABS.includes(this.query.tab) ? this.query.tab : 'active';
  }

  followAddress() {
    const tab = this.currentTab();
    this.view.showTab(tab);
    if (!this.loadedTabs.has(tab)) {
      this.loadedTabs.add(tab);
      if (tab === 'active') {
        this.loadAssignments();
      } else {
        this.loadAudits();
      }
    }
  }

  loadAssignments() {
    return this.load(this.view.regions.active, () => AssignmentModel.list('ACTIVE'), (assignments) => {
      this.assignments = assignments.map(describeAssignment);
      this.renderAssignments();
    });
  }

  loadAudits() {
    return this.load(this.view.regions.audits, () => AssignmentModel.audits(), (audits) => {
      this.audits = audits;
      this.renderAudits();
    });
  }

  // A list is only redrawn while it shows data, never over its loading or error state.

  renderAssignments() {
    if (this.isReady(this.view.regions.active)) {
      this.view.showAssignments(filterAssignments(this.assignments, this.search.assignments), this.assignments.length);
    }
  }

  renderAudits() {
    if (this.isReady(this.view.regions.audits)) {
      this.view.showAudits(filterAudits(this.audits, this.search.audits), this.audits.length);
    }
  }
}
