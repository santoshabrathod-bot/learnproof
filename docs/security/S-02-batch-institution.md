# S-02: `batch_institution` reveals which centre owns any batch

Label: **VERIFIED GAP**. Severity: Low–Medium (information disclosure, no child data).
Separate from P0-04; migration 52 deliberately keeps this function callable by signed-in users,
because the `batch_teachers_select` policy depends on it.

## Finding

`public.batch_institution(p_batch uuid)` (migration 20261216000041, line 48) is
`SECURITY DEFINER`, returns `institution_id` for **any** batch ID, with no check that the caller
belongs to that centre. Any signed-in account (including any parent) that obtains a batch ID can
learn which centre it belongs to. Before migration 52, signed-out callers could too.

## Proposed fix (PROPOSED IMPLEMENTATION, needs separate approval)

Option A (preferred): return the institution only when the caller is a member of it or teaches the
batch; otherwise return NULL. The `batch_teachers_select` policy keeps working because legitimate
viewers are members.

Option B: move the function to a non-exposed schema (e.g. `private`) so the API cannot call it,
keeping it usable inside policies.

Either way: new migration + rollback + test that a parent and an unrelated centre get NULL/denied,
owners and assigned teachers still see their batch-teacher rows. Test on an isolated copy only.
Not started; awaiting approval.
