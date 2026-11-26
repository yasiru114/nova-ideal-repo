// Activity log controller.

import { ActivityModel, actionsOf, filterActivity } from '../models/ActivityModel.js';
import { createActivityView } from '../views/pages/ActivityView.js';
import { BaseController } from './BaseController.js';

export class ActivityController extends BaseController {
  start() {
    this.entries = [];
    this.filter = { search: '', action: '' };
    this.view = createActivityView({
      events: {
        onFilter: (filter) => {
          this.filter = filter;
          this.render();
        },
        onRefresh: () => this.loadEntries(),
      },
    });
    this.mount(this.view);
    this.loadEntries();
  }

  loadEntries() {
    return this.load(this.view.region, () => ActivityModel.list(), (entries) => {
      this.entries = entries;
      // The view answers with the filter that still applies (a vanished action is dropped).
      this.filter = this.view.setActions(actionsOf(entries));
      this.render();
    });
  }

  render() {
    if (this.isReady(this.view.region)) {
      this.view.showEntries(filterActivity(this.entries, this.filter), this.entries.length);
    }
  }
}
