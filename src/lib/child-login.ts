// Children without an email sign in with a username. Behind the scenes the username maps to a made-up
// address that never receives mail: the account is created already confirmed and nothing is ever sent to it.
export const CHILD_EMAIL_DOMAIN = "child.learnproof.app";

export const USERNAME_RE = /^[a-z][a-z0-9_.]{2,19}$/;

export function childEmail(username: string): string {
  return `${username.trim().toLowerCase()}@${CHILD_EMAIL_DOMAIN}`;
}

// A sign-in box accepts an email or a username.
export function loginEmail(input: string): string {
  const v = input.trim().toLowerCase();
  return v.includes("@") ? v : childEmail(v);
}
