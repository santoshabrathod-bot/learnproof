import type { Metadata } from "next";
import { Card, PageTitle } from "@/components/ui";
import { LinkParentForm } from "@/components/forms";
import { getPolicyVersion } from "@/lib/curriculum";

export const metadata: Metadata = { title: "Link a child" };

export default async function LinkPage() {
  const policyVersion = await getPolicyVersion();
  return (
    <>
      <PageTitle
        title="Link your child's account"
        subtitle="Your child can create a code on their My Performance page."
      />
      <Card>
        <LinkParentForm policyVersion={policyVersion} />
      </Card>
    </>
  );
}
