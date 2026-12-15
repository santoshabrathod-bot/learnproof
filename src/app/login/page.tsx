import Link from "next/link";
import type { Metadata } from "next";
import { LoginForm } from "@/components/forms";
import { Card } from "@/components/ui";

export const metadata: Metadata = { title: "Sign in" };

export default function LoginPage() {
  return (
    <main id="main" className="mx-auto w-full max-w-md px-4 py-12">
      <Link href="/" className="text-lg font-bold text-accent">
        LearnProof
      </Link>
      <Card title="Sign in" className="mt-6">
        <LoginForm />
        <p className="mt-4 text-sm text-muted">
          Students without an email: use the username and password your parent made for you.
        </p>
        <p className="mt-2 text-sm text-muted">
          New here?{" "}
          <Link href="/signup" className="font-medium text-accent underline">
            Create an account
          </Link>
        </p>
      </Card>
    </main>
  );
}
