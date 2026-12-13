export type ActionState = {
  ok?: boolean;
  error?: string;
  fieldErrors?: Record<string, string>;
  message?: string;
  code?: string;
};

export const initialState: ActionState = {};
