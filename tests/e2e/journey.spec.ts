// Authenticated end-to-end journey against a real Supabase project (dev only).
// Prepare with scripts/dev-test-users.sql, run with E2E_AUTH=1, clean up with
// scripts/dev-test-cleanup.sql. Covers acceptance tests 1, 2, 3 to 8 (fixed assessment and report), 12 and 13.
import { expect, test, type Browser, type Page } from "@playwright/test";

const PASSWORD = "LearnProof-Test-1!";
const CHILD = "Meera Journey";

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

let childUrl = "";
let claimCode = "";
let enrolCode = "";
let teacherCode = "";

test("Test 1: parent adds a child with consent and creates a login code", async ({
  browser,
}) => {
  const page = await login(browser, "parent");
  await expect(
    page.getByRole("heading", { name: "My children" }),
  ).toBeVisible();
  await expect(page.getByText("No children added yet")).toBeVisible();
  await page.goto("/p/children/new");
  await page.getByLabel("Child's name").fill(CHILD);
  await page.getByLabel("Class", { exact: true }).selectOption("7");
  // Consent is required.
  await page
    .getByRole("button", { name: "Add child and give consent" })
    .click();
  await expect(
    page.getByText("You need to give consent to continue"),
  ).toBeVisible();
  await page.getByLabel(/I have read the notice/).check();
  await page
    .getByRole("button", { name: "Add child and give consent" })
    .click();
  await expect(
    page.getByText("Child added and consent recorded."),
  ).toBeVisible();
  await page.goto("/p");
  await page.getByRole("link", { name: new RegExp(CHILD) }).click();
  childUrl = page.url();
  await expect(page.getByRole("heading", { name: CHILD })).toBeVisible();
  await page
    .getByRole("button", { name: "Create a login code for my child" })
    .click();
  const code = page.locator("p.font-mono").first();
  await expect(code).toHaveText(/^[A-Z2-9]{8}$/);
  claimCode = (await code.textContent())!;
  await page.context().close();
});

test("Test 2: student claims the record and registers Class 7 Fractions learned in tuition", async ({
  browser,
}) => {
  const page = await login(browser, "student");
  await expect(
    page.getByRole("heading", { name: "Welcome to LearnProof" }),
  ).toBeVisible();
  await page.getByLabel("Code from your parent").fill("ZZZZZZZZ");
  await page.getByRole("button", { name: "Link my account" }).click();
  await expect(page.getByText("code not valid or expired")).toBeVisible();
  await page.getByLabel("Code from your parent").fill(claimCode);
  await page.getByRole("button", { name: "Link my account" }).click();
  await expect(page.getByText(/Linked\./)).toBeVisible();
  await page.goto("/s/topics/new");
  await expect(page.getByLabel("Class", { exact: true })).toHaveValue("Class 7");
  await page.getByLabel("Subject").selectOption({ label: "Mathematics" });
  await page.getByLabel("Search chapters and topics").fill("fractions");
  await page
    .getByLabel("Chapter")
    .selectOption({ label: "Mathematics · 8. Working with Fractions" });
  await page
    .getByLabel("Topic", { exact: true })
    .selectOption({ label: "Multiplying two fractions" });
  await page.getByLabel("Where did you learn it?").selectOption("tuition");
  await page.getByRole("button", { name: "Register topic" }).click();
  await expect(page.getByText(/Topic registered/)).toBeVisible();
  await page.goto("/s/record");
  await expect(page.getByText("Multiplying two fractions")).toBeVisible();
  await expect(page.getByText(/Tuition or coaching/)).toBeVisible();
  await page.context().close();
});

test("Tests 3 to 8: student takes the Fractions assessment and gets an honest report", async ({
  browser,
}) => {
  const page = await login(browser, "student");
  await page.getByRole("button", { name: "Start assessment" }).click();
  await page.waitForURL(/\/s\/assess\//);
  await expect(page.getByText(/drafts that a teacher has not reviewed/)).toBeVisible();
  for (let i = 0; i < 12; i++) {
    await expect(page.getByText(`Question ${i + 1} of 12`)).toBeVisible();
    // No right or wrong feedback is ever shown while answering.
    await expect(page.getByText(/incorrect|well done|that.s right/i)).toHaveCount(0);
    const radios = page.getByRole("radio");
    if ((await radios.count()) > 0) await radios.first().check();
    else await page.getByLabel(/Work out/).fill("1/2");
    await page.getByRole("button", { name: /^Save/ }).click();
  }
  await expect(page.getByText("All 12 questions answered")).toBeVisible();
  await page.getByRole("button", { name: "See the report" }).click();
  await page.waitForURL(/\/s\/reports\//);
  await expect(page.getByRole("heading", { name: /diagnostic report/ })).toBeVisible();
  await expect(page.getByText(/initial reading from 12 questions/)).toBeVisible();
  await expect(page.getByText("Six skills")).toBeVisible();
  await expect(page.getByText("Misunderstandings spotted")).toBeVisible();
  await expect(page.getByText(/not a\s+final grade/)).toBeVisible();
  await page.context().close();
});

test("the linked parent can read the report, another parent cannot", async ({
  browser,
}) => {
  const parent = await login(browser, "parent");
  await parent.goto(childUrl);
  await parent.getByRole("link", { name: "View report" }).first().click();
  await expect(parent.getByRole("heading", { name: /diagnostic report/ })).toBeVisible();
  const reportUrl = parent.url();
  await parent.context().close();
  const other = await login(browser, "other-parent");
  const res = await other.goto(reportUrl);
  expect(res?.status()).toBe(404);
  await other.context().close();
});

test("Test 13: another parent cannot see the child's records", async ({
  browser,
}) => {
  const page = await login(browser, "other-parent");
  await expect(page.getByText("No children added yet")).toBeVisible();
  const res = await page.goto(childUrl);
  expect(res?.status()).toBe(404);
  await page.goto("/s");
  await expect(page).toHaveURL(/\/p$/); // wrong role is sent back to their own home
  await page.context().close();
});

test("centre owner creates a centre, batch and enrolment code; teacher joins", async ({
  browser,
}) => {
  const page = await login(browser, "owner");
  await page.getByLabel("Centre name").fill("Journey Tuition");
  await page.getByRole("button", { name: "Create centre" }).click();
  await expect(
    page.getByRole("heading", { name: "Journey Tuition" }),
  ).toBeVisible();
  await page.getByLabel("Batch name").fill("Class 7 Maths");
  await page.getByRole("button", { name: "Add batch" }).click();
  await expect(page.getByText("Batch created.")).toBeVisible();
  await page
    .getByRole("button", { name: "Create parent enrolment code" })
    .click();
  const codes = page.locator("p.font-mono");
  await expect(codes.first()).toHaveText(/^[A-Z2-9]{8}$/);
  enrolCode = (await codes.first().textContent())!;
  await page.getByRole("button", { name: "Create teacher code" }).click();
  await expect(codes.nth(1)).toHaveText(/^[A-Z2-9]{8}$/);
  teacherCode = (await codes.nth(1).textContent())!;
  await expect(page.getByText("No students yet")).toBeVisible();
  await page.context().close();

  const teacher = await login(browser, "teacher");
  await teacher
    .getByLabel("Invite code from your centre owner")
    .fill(teacherCode);
  await teacher.getByRole("button", { name: "Join centre" }).click();
  await expect(
    teacher.getByRole("heading", { name: "Journey Tuition" }),
  ).toBeVisible();
  await expect(
    teacher.getByText("Only the centre owner can invite teachers."),
  ).toBeVisible();
  await teacher.context().close();
});

test("Test 12: teacher sees results only after the parent shares, and not after they stop", async ({
  browser,
}) => {
  const parent = await login(browser, "parent");
  await parent.goto(childUrl);
  await parent.getByLabel("Code from the tuition centre").fill(enrolCode);
  await parent
    .getByRole("button", { name: "Share results with centre" })
    .click();
  await expect(parent.getByText("Tick the box to agree")).toBeVisible();
  await parent.getByLabel(/I agree to share/).check();
  await parent
    .getByRole("button", { name: "Share results with centre" })
    .click();
  await expect(
    parent.getByText(/Shared\. The centre can now see/),
  ).toBeVisible();

  const teacher = await login(browser, "teacher");
  await expect(teacher.getByText(CHILD)).toBeVisible();
  await teacher.context().close();

  await parent.goto(childUrl);
  await expect(parent.getByText("Journey Tuition")).toBeVisible();
  await parent.getByRole("button", { name: "Stop sharing" }).click();
  await expect(
    parent.getByText(/Results are not shared with any centre/),
  ).toBeVisible();

  const teacher2 = await login(browser, "teacher");
  await expect(teacher2.getByText("No students yet")).toBeVisible();
  await teacher2.context().close();

  // The child's history stays with the family.
  await parent.goto(childUrl);
  await expect(parent.getByText("Multiplying two fractions")).toBeVisible();
  await parent.context().close();
});
