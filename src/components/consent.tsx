// Plain-language notice shown before a parent consents. DRAFT: needs review by an
// Indian privacy lawyer before launch (see the Phase 0 plan).
export function ConsentNotice({ policyVersion }: { policyVersion: string }) {
  return (
    <details
      className="rounded-lg border border-line bg-slate-50 p-3 text-sm"
      open
    >
      <summary className="cursor-pointer font-semibold">
        What you are agreeing to (notice {policyVersion})
      </summary>
      <ul className="mt-2 list-disc space-y-1 pl-5 text-slate-700">
        <li>
          LearnProof stores your child&apos;s name, class, the topics they
          register, their answers and assessment results.
        </li>
        <li>
          An AI model helps evaluate answers. It sees only the answers and the
          class and topic, never your child&apos;s name or contact details. Your
          child&apos;s data is not used to train AI models.
        </li>
        <li>
          We show no advertising to children and do not track them for
          marketing.
        </li>
        <li>
          Results are visible to your child and to you. A tuition centre sees
          results only if you choose to share them, and you can stop sharing at
          any time. Your child keeps their full history.
        </li>
        <li>
          You can ask us to export or delete your child&apos;s data, and
          withdraw consent, from your account settings.
        </li>
        <li>
          You confirm that you are this child&apos;s parent or lawful guardian
          and are 18 or older.
        </li>
      </ul>
    </details>
  );
}
