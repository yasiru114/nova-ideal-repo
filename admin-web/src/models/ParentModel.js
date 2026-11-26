// Parent accounts.

import { apiPath, http } from '../core/http.js';

export function filterParents(parents, { search = '', status = '' } = {}) {
  const needle = search.trim().toLowerCase();
  return parents.filter((parent) => {
    if (status && parent.status !== status) {
      return false;
    }
    if (!needle) {
      return true;
    }
    const haystack = [parent.fullName, parent.phone, parent.email, parent.address].filter(Boolean).join(' ').toLowerCase();
    return haystack.includes(needle);
  });
}

export const ParentModel = {
  list() {
    return http.get('/api/admin/parents');
  },

  /** { parent, students, invoices } */
  get(id) {
    return http.get(apiPath`/api/admin/parents/${id}`);
  },

  /** status is 'ACTIVE' or 'DISABLED'. A disabled parent cannot sign in. */
  setStatus(id, status) {
    return http.put(apiPath`/api/admin/parents/${id}/status`, { status });
  },
};
