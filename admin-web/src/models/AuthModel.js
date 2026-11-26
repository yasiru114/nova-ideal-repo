// Authentication: sign in, the current administrator, password change, sign out.

import { ApiError, ErrorKind, http } from '../core/http.js';
import { session } from '../core/session.js';

export const ADMIN_ONLY_MESSAGE =
  'This console is for NovaSys administrators only. Parents and drivers should use the mobile app.';

/** Same rule as the server: 8 to 72 characters with at least one letter and one number. */
export function passwordProblem(password) {
  const value = String(password ?? '');
  if (value.length < 8 || value.length > 72) {
    return 'Password must be 8 to 72 characters';
  }
  if (!/[A-Za-z]/.test(value) || !/\d/.test(value)) {
    return 'Password must contain at least one letter and one number';
  }
  return null;
}

export const AuthModel = {
  /**
   * Signs in and stores the session. Only ADMIN accounts are accepted: for any other role the
   * token is thrown away without being stored and the sign-in fails.
   */
  async signIn({ identifier, password, remember = false }) {
    const response = await http.post('/api/auth/login', { identifier: identifier.trim(), password }, { auth: false });
    if (response?.user?.role !== 'ADMIN' || !response.token) {
      throw new ApiError({ kind: ErrorKind.FORBIDDEN, status: 403, message: ADMIN_ONLY_MESSAGE });
    }
    session.start({
      token: response.token,
      user: response.user,
      expiresInMinutes: response.expiresInMinutes,
      remember,
    });
    return response.user;
  },

  /** The signed-in administrator as stored at sign-in. */
  currentUser() {
    return session.getUser();
  },

  /** Asks the server who the token belongs to. Also proves the token is still accepted. */
  me() {
    return http.get('/api/auth/me');
  },

  /**
   * Changes the password. The server then refuses every token issued before the change, the one
   * that sent this request included, and answers with a new one: storing it keeps the
   * administrator signed in here while every other device is signed out.
   */
  async changePassword({ currentPassword, newPassword }) {
    const response = await http.put('/api/auth/password', { currentPassword, newPassword });
    session.renew({ token: response?.token, user: response?.user, expiresInMinutes: response?.expiresInMinutes });
  },

  /** True when the backend answers at all; used by the sign-in page before asking for a password. */
  async serverIsUp() {
    const health = await http.get('/api/health', { auth: false });
    return health?.status === 'UP';
  },

  signOut() {
    session.end();
  },
};
