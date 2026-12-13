import type { Metadata } from "next";
import { Card, Notice, PageTitle } from "@/components/ui";
import { AddChildForm } from "@/components/forms";
import { getPolicyVersion } from "@/lib/curriculum";
import { createClient } from "@/lib/supabase/server";

export const metadata: Metadata = { title: "Add a child" };

export default async function AddChildPage() {
  const supabase = await createClient();
  const [policyVersion, { data: parent }] = await Promise.all([
    getPolicyVersion(),
    supabase.from("parents").select("adult_attested_at").maybeSingle(),
  ]);
  return (
    <>
      <PageTitle
        title="Add a child"
        subtitle="Your consent is recorded and kept as part of the child's history."
      />
      {!parent?.adult_attested_at ? (
        <Notice tone="error">
          Your account has not confirmed that you are an adult parent or
          guardian, so you cannot add a child. Please contact support.
        </Notice>
      ) : (
        <Card>
          <AddChildForm policyVersion={policyVersion} />
        </Card>
      )}
    </>
  );
}
