import { Button, Card } from "@/components/ui";
import { setConsent } from "@/app/actions/family";
import { createClient } from "@/lib/supabase/server";

type Row = { decision: "granted" | "withdrawn"; created_at: string };

// Privacy choices a parent can change for one child. Each switch is saved in a permanent log and the
// feature that uses it checks it every time, so a switch here always does something.
export async function PrivacyChoices({
  studentId,
  policyVersion,
  className,
}: {
  studentId: string;
  policyVersion: string;
  className?: string;
}) {
  const supabase = await createClient();
  const { data } = await supabase
    .from("consent_records")
    .select("decision, created_at")
    .eq("student_id", studentId)
    .eq("purpose", "ai_evaluation")
    .order("created_at", { ascending: false })
    .limit(1)
    .returns<Row[]>();
  const latest = data?.[0];
  const on = latest?.decision === "granted";
  return (
    <Card title="Privacy choices" className={className}>
      <div className="flex items-start justify-between gap-3 text-sm">
        <div>
          <p className="font-medium">Written feedback from AI</p>
          <p className="text-xs text-muted">
            When on, the wrong answers on a report can be explained by an AI. Only the question, your child&apos;s
            answer and the solution are sent, never a name. {on ? "It is on now." : "It is off now."}
            {latest ? ` Last changed ${new Date(latest.created_at).toLocaleDateString("en-IN")}.` : ""}
          </p>
        </div>
        <form action={setConsent}>
          <input type="hidden" name="studentId" value={studentId} />
          <input type="hidden" name="purpose" value="ai_evaluation" />
          <input type="hidden" name="decision" value={on ? "withdrawn" : "granted"} />
          <input type="hidden" name="policyVersion" value={policyVersion} />
          <Button type="submit" variant={on ? "danger" : "secondary"}>
            {on ? "Switch off" : "Switch on"}
          </Button>
        </form>
      </div>
      <p className="mt-3 text-xs text-muted">
        Sharing with a tuition centre is managed in the section below. Every change here is kept in a log.
      </p>
    </Card>
  );
}
