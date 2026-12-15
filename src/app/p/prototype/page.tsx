import type { Metadata } from "next";
import { GymPrototype } from "@/components/gym-prototype";

export const metadata: Metadata = { title: "Cognitive Gym prototype" };

// Fixed sample data, so any signed-in parent can preview the design. No student data is read.
export default function Page() {
  return <GymPrototype />;
}
