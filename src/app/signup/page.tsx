import Link from "next/link";
import type { Metadata } from "next";
import { SignUpForm } from "@/components/forms";
import { Card } from "@/components/ui";

export const metadata: Metadata = { title: "Create account" };

export default async function SignUpPage({
  searchParams,
}: {
  searchParams: Promise<{ role?: string }>;
}) {
  const { role } = await searchParams;
  return (
    <main id="main" className="mx-auto w-full max-w-md px-4 py-12">
      <Link href="/" className="text-lg font-bold text-accent">
        LearnProof
      </Link>
      <Card title="Create your account" className="mt-6">
        <SignUpForm initialRole={role ?? "parent"} />
        <p className="mt-4 text-sm text-muted">
          Already registered?{" "}
          <Link href="/login" className="font-medium text-accent underline">
            Sign in
          </Link>
        </p>
      </Card>
    </main>
  );
}
