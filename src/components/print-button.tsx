"use client";

import { Button } from "@/components/ui";

// Closed <details> hide their content on paper, so open them all for printing and restore afterwards.
function printReport() {
  const closed = Array.from(document.querySelectorAll<HTMLDetailsElement>("details:not([open])"));
  closed.forEach((d) => (d.open = true));
  const restore = () => {
    closed.forEach((d) => (d.open = false));
    window.removeEventListener("afterprint", restore);
  };
  window.addEventListener("afterprint", restore);
  window.print();
}

export function PrintButton() {
  return (
    <Button type="button" variant="secondary" onClick={printReport} className="print:hidden">
      Print report
    </Button>
  );
}
