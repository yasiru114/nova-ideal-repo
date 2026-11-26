// Reports page controller: preview a report and export it as CSV.

import { downloadBlob } from '../core/files.js';
import { REPORT_TYPES, ReportModel, defaultReportRange, reportRangeProblem } from '../models/ReportModel.js';
import { createReportsView } from '../views/pages/ReportsView.js';
import { BaseController } from './BaseController.js';

export class ReportsController extends BaseController {
  start() {
    this.filter = { type: REPORT_TYPES[0].type, ...defaultReportRange() };
    this.view = createReportsView({
      types: REPORT_TYPES,
      filter: this.filter,
      events: {
        onChange: (filter) => this.changeFilter(filter),
        onRefresh: () => this.preview(),
        onExport: () => this.exportCsv(),
      },
    });
    this.mount(this.view);
    this.preview();
  }

  /**
   * The preview only reads data (the server records exports, not previews), so it follows the
   * choices on the page: it loads when the page opens and again whenever the type or a date changes.
   */
  changeFilter(filter) {
    this.filter = filter;
    this.preview();
  }

  rangeIsValid() {
    const problem = reportRangeProblem(this.filter.from, this.filter.to);
    this.view.showProblem(problem);
    return !problem;
  }

  preview() {
    if (!this.rangeIsValid()) {
      // Nothing is requested for dates the server would refuse. The report on screen stays:
      // its heading says which report and dates it shows.
      return false;
    }
    const filter = { ...this.filter };
    return this.load(this.view.regions.preview, () => ReportModel.preview(filter), (report) => this.view.showReport(report));
  }

  exportCsv() {
    if (!this.rangeIsValid()) {
      return false;
    }
    const filter = { ...this.filter };
    return this.perform(() => ReportModel.exportCsv(filter), {
      success: (file) => `Report exported as ${file.fileName}.`,
      onSuccess: (file) => downloadBlob(file.blob, file.fileName),
    });
  }
}
