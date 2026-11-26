// Parents page controller.

import { ParentModel, filterParents } from '../models/ParentModel.js';
import { createParentsView, openParentDrawer, openParentStatusDialog } from '../views/pages/ParentsView.js';
import { BaseController } from './BaseController.js';

export class ParentsController extends BaseController {
  start() {
    this.parents = [];
    this.filters = { search: '', status: '' };
    this.drawer = null;

    this.view = createParentsView({
      events: {
        onFilter: (filters) => {
          this.filters = filters;
          this.render();
        },
        onOpen: (parent) => this.router.navigate(`/parents/${parent.id}`),
      },
    });
    this.mount(this.view);
    this.loadParents();
    this.followAddress();
  }

  onRouteChange({ params }) {
    this.params = params;
    this.followAddress();
  }

  followAddress() {
    this.view.setSelected(this.params.id ?? null);
    this.followDetail(this.params.id, () => this.router.navigate('/parents'), (id, onClose) => this.openParent(id, onClose));
  }

  loadParents({ quiet = false } = {}) {
    return this.load(
      this.view.region,
      () => ParentModel.list(),
      (parents) => {
        this.parents = parents;
        this.render();
      },
      { quiet },
    );
  }

  render() {
    if (!this.isReady(this.view.region)) {
      return; // the list is loading or showing an error
    }
    this.view.showParents(filterParents(this.parents, this.filters), this.parents.length);
    this.view.setSelected(this.params.id ?? null);
  }

  openParent(id, onClose) {
    this.drawer = openParentDrawer({ onClose, events: { onSetStatus: (parent, status) => this.setStatus(parent, status) } });
    this.loadParent(id);
    return this.drawer;
  }

  loadParent(id, { quiet = false } = {}) {
    const { drawer } = this;
    return this.load(drawer.region, () => ParentModel.get(id), (detail) => drawer.showParent(detail), { quiet });
  }

  setStatus(parent, status) {
    const reload = () => {
      this.loadParents({ quiet: true });
      if (String(this.detailId) === String(parent.id)) {
        this.loadParent(parent.id, { quiet: true });
      }
    };
    openParentStatusDialog({
      parent,
      status,
      onConfirm: (values, dialog) =>
        this.perform(() => ParentModel.setStatus(parent.id, status), {
          form: dialog,
          success: status === 'DISABLED' ? `${parent.fullName}'s account is disabled.` : `${parent.fullName}'s account is enabled.`,
          onSuccess: reload,
          onConflict: reload,
        }),
    });
  }
}
