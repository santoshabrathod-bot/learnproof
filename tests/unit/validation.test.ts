import { describe, expect, it } from "vitest";
import {
  addChildSchema,
  codeSchema,
  loginSchema,
  signUpSchema,
  topicSchema,
} from "@/lib/validation";

const uuid = "11111111-1111-4111-8111-111111111111";

describe("signUpSchema", () => {
  const base = {
    role: "parent",
    fullName: "Asha Rao",
    email: "ASHA@Example.com",
    password: "a-long-password",
    adultAttested: true,
  } as const;

  it("normalises email and accepts a valid parent", () => {
    const r = signUpSchema.safeParse(base);
    expect(r.success && r.data.email).toBe("asha@example.com");
  });
  it("rejects the admin role", () => {
    expect(signUpSchema.safeParse({ ...base, role: "admin" }).success).toBe(
      false,
    );
  });
  it("requires parents to attest they are adults", () => {
    expect(
      signUpSchema.safeParse({ ...base, adultAttested: false }).success,
    ).toBe(false);
  });
  it("does not require attestation from students", () => {
    expect(
      signUpSchema.safeParse({ ...base, role: "student", adultAttested: false })
        .success,
    ).toBe(true);
  });
  it("rejects short passwords", () => {
    expect(signUpSchema.safeParse({ ...base, password: "short" }).success).toBe(
      false,
    );
  });
});

describe("loginSchema", () => {
  it("needs both fields", () => {
    expect(
      loginSchema.safeParse({ email: "a@b.co", password: "" }).success,
    ).toBe(false);
    expect(
      loginSchema.safeParse({ email: "a@b.co", password: "x" }).success,
    ).toBe(true);
  });
});

describe("addChildSchema", () => {
  const base = {
    fullName: "Meera",
    classLevel: "7",
    relationship: "mother",
    consent: true,
  };
  it("accepts classes 5 to 12 only", () => {
    expect(addChildSchema.safeParse(base).success).toBe(true);
    expect(addChildSchema.safeParse({ ...base, classLevel: "4" }).success).toBe(
      false,
    );
    expect(
      addChildSchema.safeParse({ ...base, classLevel: "13" }).success,
    ).toBe(false);
  });
  it("will not accept missing consent", () => {
    expect(addChildSchema.safeParse({ ...base, consent: false }).success).toBe(
      false,
    );
  });
});

describe("codeSchema", () => {
  it("uppercases and accepts 8-character codes", () => {
    const r = codeSchema.safeParse({ code: " abcd2345 " });
    expect(r.success && r.data.code).toBe("ABCD2345");
  });
  it("rejects confusable characters and wrong lengths", () => {
    expect(codeSchema.safeParse({ code: "ABCD1234" }).success).toBe(false);
    expect(codeSchema.safeParse({ code: "ABC" }).success).toBe(false);
  });
});

describe("topicSchema", () => {
  const base = { studentId: uuid, source: "tuition", learnedOn: "2026-12-10" };
  it("accepts a listed topic", () => {
    expect(topicSchema.safeParse({ ...base, topicId: uuid }).success).toBe(
      true,
    );
  });
  it("accepts a manual topic only with a chapter and a name", () => {
    expect(
      topicSchema.safeParse({
        ...base,
        chapterId: uuid,
        customTitle: "Mixed numbers",
      }).success,
    ).toBe(true);
    expect(
      topicSchema.safeParse({ ...base, chapterId: uuid, customTitle: "" })
        .success,
    ).toBe(false);
    expect(topicSchema.safeParse({ ...base }).success).toBe(false);
  });
  it("rejects unknown learning sources and bad confidence", () => {
    expect(
      topicSchema.safeParse({ ...base, topicId: uuid, source: "youtube" })
        .success,
    ).toBe(false);
    expect(
      topicSchema.safeParse({ ...base, topicId: uuid, confidence: "9" })
        .success,
    ).toBe(false);
  });
});
