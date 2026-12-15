// Signed-in practice workout check against the dev Supabase project.
// Run AFTER journey.spec.ts (it needs the linked student with the Fractions topic registered):
//   E2E_AUTH=1 PW_CHROME_PATH=/usr/bin/google-chrome npx playwright test --trace off tests/e2e/workouts.spec.ts
// Not run in the cloud sandbox, which cannot reach Supabase.
import { expect, test, type Browser, type Page } from "@playwright/test";

const PASSWORD = "LearnProof-Test-1!";

test.skip(!process.env.E2E_AUTH, "set E2E_AUTH=1 with dev test users prepared");
test.describe.configure({ mode: "serial" });

async function login(browser: Browser, who: string): Promise<Page> {
  const context = await browser.newContext();
  const page = await context.newPage();
  await page.goto("/login");
  await page.getByLabel("Email").fill(`e2e-${who}@learnproof.test`);
  await page.getByLabel("Password").fill(PASSWORD);
  await page.getByRole("button", { name: "Sign in" }).click();
  await page.waitForURL(/\/(s|p|c)$/);
  return page;
}

test("student sees practice workouts and opens one", async ({ browser }) => {
  const page = await login(browser, "student");
  await expect(page.getByText("Practice workouts")).toBeVisible();
  await page.getByRole("button", { name: /^(Start|Continue)$/ }).first().click();
  await page.waitForURL(/\/s\/workout\//);
  // Drafts are playable but must say they are unreviewed.
  await expect(page.getByText(/draft that a teacher has not reviewed/)).toBeVisible();
  // The answer key is never sent to the page.
  const html = await page.content();
  expect(html).not.toContain("expected_answer");
  await page.context().close();
});

test("another parent cannot open the student's workout", async ({ browser }) => {
  const student = await login(browser, "student");
  await student.getByRole("button", { name: /^(Start|Continue)$/ }).first().click();
  await student.waitForURL(/\/s\/workout\//);
  const id = student.url().split("/").pop()!;
  await student.context().close();
  const other = await login(browser, "other-parent");
  const res = await other.goto(`/p/workout/${id}`);
  expect(res?.status()).toBe(404);
  await other.context().close();
});
