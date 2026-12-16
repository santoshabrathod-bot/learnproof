import { expect, test } from "@playwright/test";

test("landing page states the product and has no horizontal scroll", async ({
  page,
}) => {
  await page.goto("/");
  await expect(page.getByRole("heading", { level: 1 })).toHaveText(
    "Measure. Diagnose. Improve. Prove.",
  );
  await expect(page.getByText("does not teach chapters")).toBeVisible();
  const overflow = await page.evaluate(
    () =>
      document.documentElement.scrollWidth -
      document.documentElement.clientWidth,
  );
  expect(overflow).toBeLessThanOrEqual(0);
});

test("sign-up shows parent attestation and validates input", async ({
  page,
}) => {
  await page.goto("/signup?role=parent");
  await expect(page.getByLabel(/I confirm I am 18 or older/)).toBeVisible();
  await page.getByRole("button", { name: "Create account" }).click();
  await expect(
    page.getByRole("alert").filter({ hasText: "highlighted fields" }),
  ).toBeVisible();
});

test("student sign-up explains the parent consent requirement", async ({
  page,
}) => {
  await page.goto("/signup?role=student");
  await expect(
    page.getByText(/need a parent or guardian to link/),
  ).toBeVisible();
  await expect(page.getByLabel(/I confirm I am 18 or older/)).toHaveCount(0);
});

test("login rejects empty submission without leaving the page", async ({
  page,
}) => {
  await page.goto("/login");
  await page.getByRole("button", { name: "Sign in" }).click();
  await expect(page).toHaveURL(/\/login$/);
  await expect(
    page.getByRole("alert").filter({ hasText: "highlighted fields" }),
  ).toBeVisible();
});

for (const path of [
  "/s",
  "/s/topics/new",
  "/p",
  "/p/children/new",
  "/c",
  "/admin",
  "/s/assess/00000000-0000-4000-8000-000000000000",
  "/s/reports/00000000-0000-4000-8000-000000000000",
  "/p/assess/00000000-0000-4000-8000-000000000000",
  "/p/reports/00000000-0000-4000-8000-000000000000",
  "/c/reports/00000000-0000-4000-8000-000000000000",
  "/s/cognitive/00000000-0000-4000-8000-000000000000",
  "/p/cognitive/00000000-0000-4000-8000-000000000000",
  "/c/cognitive/00000000-0000-4000-8000-000000000000",
  "/admin/cognitive-sample",
  "/admin/framework",
  "/admin/studio/analytics",
  "/admin/studio/library",
  "/admin/studio/review",
  "/admin/studio/generate",
  "/admin/studio/templates",
  "/admin/studio/curriculum",
  "/admin/studio",
  "/p/cognitive/sample",
  "/p/prototype",
  "/s/followups/00000000-0000-4000-8000-000000000000",
  "/p/followups/00000000-0000-4000-8000-000000000000",
  "/s/cogassess/00000000-0000-4000-8000-000000000000",
  "/p/cogassess/00000000-0000-4000-8000-000000000000",
  "/s/workout/00000000-0000-4000-8000-000000000000",
  "/p/workout/00000000-0000-4000-8000-000000000000",
  "/c/batches/00000000-0000-4000-8000-000000000000",
  "/c/materials",
  "/c/papers",
  "/c/papers/00000000-0000-4000-8000-000000000000",
]) {
  test(`signed-out visitors cannot open ${path}`, async ({ page }) => {
    await page.goto(path);
    await expect(page).toHaveURL(/\/login$/);
  });
}

test("security headers are set", async ({ request }) => {
  const res = await request.get("/");
  expect(res.headers()["x-frame-options"]).toBe("DENY");
  expect(res.headers()["x-content-type-options"]).toBe("nosniff");
});
