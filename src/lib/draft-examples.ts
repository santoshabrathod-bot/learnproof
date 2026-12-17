// One correct reply for each workout format, used as the worked example in the AI prompt. A unit test runs every one
// through the checker, so the example always matches what the checker accepts.
type Json = Record<string, unknown>;
const fb = (right: string, wrong: string, reveal?: string) => ({ right, wrong, ...(reveal ? { reveal } : {}) });

export const EXAMPLES: Record<string, Json> = {
  brain_dump: {
    title: "Everything about a closed circuit",
    expected_answer: "cell, bulb, wire, switch, closed circuit, conductor",
    play: { problem: "You have 60 seconds. Type every word or fact you remember about electric circuits. Separate them with commas." },
    steps: [{ id: "dump", text: "Type what you remember. Use commas between items.", marks: 4, answer: { type: "recall", pass: 0.6, groups: [["cell", "battery"], ["bulb", "lamp"], ["wire", "wires"], ["switch"], ["closed circuit", "complete circuit"], ["conductor", "conductors"]], feedback: fb("Great recall. You named most of the key ideas.", "Some key words are missing. Look at the list shown and try again later.") } }],
    hint_ladder: [],
  },
  mythbuster: {
    title: "Does a gap stop the bulb?",
    expected_answer: "A gap breaks the path, so the bulb will not glow",
    play: { parts: [{ t: "A pupil says: " }, { t: "the bulb still glows when the circuit has a gap", pick: true }, { t: " because current can jump across." }] },
    steps: [
      { id: "phrase", text: "Tap the part of the claim that is wrong.", marks: 1, retry: true, answer: { type: "span", correct: 1, feedback: fb("Yes, that is the faulty idea.", "Not that part. Look for the claim about the gap.") } },
      { id: "reason", text: "Why is the claim wrong?", marks: 2, retry: true, requires: "phrase", answer: { type: "mcq", options: [{ id: "a", text: "Current needs a complete path to flow" }, { id: "b", text: "Bulbs only glow in the dark" }, { id: "c", text: "Wires use up the current" }], correct: "a", feedback: fb("Right. Current flows only round a complete path.", "Think about what a gap does to the path.") } },
      { id: "patch", text: "Which sentence fixes the claim?", marks: 2, requires: "reason", answer: { type: "mcq", options: [{ id: "a", text: "A gap breaks the path, so the bulb does not glow" }, { id: "b", text: "A gap makes the bulb glow brighter" }], correct: "a", feedback: fb("Well done, the claim is now correct.", "Read both sentences against the idea of a complete path.") } },
    ],
    hint_ladder: [{ step: "reason", levels: ["Picture the current going round. What happens at a gap?"] }],
  },
  domino_chain: {
    title: "Build the glowing bulb chain",
    expected_answer: "cell, wire, switch closed, bulb glows",
    play: { problem: "Put the steps in the order in which a simple circuit makes a bulb glow." },
    steps: [
      { id: "chain", text: "Put the tiles in the right order.", marks: 3, retry: true, answer: { type: "order", options: [{ id: "t3", text: "The switch is closed" }, { id: "t1", text: "The cell pushes current" }, { id: "t4", text: "The bulb glows" }, { id: "t2", text: "Current flows through the wires" }], correct: ["t1", "t3", "t2", "t4"], feedback: fb("The chain is in order.", "Not yet. Start with what pushes the current.") } },
      { id: "why", text: "Why must the switch be closed?", marks: 1, retry: true, requires: "chain", answer: { type: "mcq", options: [{ id: "a", text: "It completes the path" }, { id: "b", text: "It makes the wire longer" }], correct: "a", feedback: fb("Yes, it completes the path.", "Think about the gap in an open switch.") } },
    ],
    hint_ladder: [],
  },
  mission_simulator: {
    title: "Fix the torch",
    expected_answer: "Close the gap in the circuit",
    play: { problem: "A torch does not light. You can check the bulb, the switch or the cell. Decide what to do first." },
    steps: [
      { id: "plan", text: "What do you check first?", marks: 2, answer: { type: "mcq", options: [{ id: "a", credit: 0, text: "Buy a new cell", feedback: "The cell was never tested, so this may waste money." }, { id: "b", credit: 1, text: "Check the circuit has no gap", feedback: "Good. A gap is the commonest cause." }, { id: "c", credit: 0.5, text: "Replace the bulb", feedback: "Possible, but check the path first." }] } },
      { id: "calc", text: "You find a loose wire. What should you do?", marks: 2, show_if: { step: "plan", chose: "b" }, answer: { type: "mcq", options: [{ id: "a", text: "Reconnect it firmly" }, { id: "b", text: "Remove it" }], correct: "a", feedback: fb("Yes, reconnecting completes the path.", "Removing it leaves the gap.") } },
      { id: "sense", text: "Does your first choice fit what you know about circuits?", marks: 1, retry: true, show_if: { step: "plan", chose: ["a", "c"] }, answer: { type: "mcq", options: [{ id: "a", credit: 0, text: "Yes, it surely fits", feedback: "Not yet: a gap would still stop the bulb." }, { id: "b", credit: 1, text: "No, check the path first", feedback: "Right, check the path first." }] } },
      { id: "calc2", text: "So what is the best first step now?", marks: 1, requires: "sense", show_if: { step: "plan", chose: ["a", "c"] }, answer: { type: "mcq", options: [{ id: "a", text: "Check for a gap" }, { id: "b", text: "Wait" }], correct: "a", feedback: fb("Yes, check for a gap.", "Waiting does not fix a gap.") } },
    ],
    hint_ladder: [],
  },
  sniper_mode: {
    title: "Spot what the bulb needs",
    expected_answer: "closed circuit",
    play: { parts: [{ t: "A 1.5 V cell, a switch and a bulb are joined by wires. The room is painted " }, { t: "blue", pick: true }, { t: " and the table is " }, { t: "2 metres", pick: true }, { t: " long. The switch is closed." }], units: ["cell", "bulb", "switch"] },
    steps: [
      { id: "read", text: "Tap the parts that do not help, then pick the part that is switched.", marks: 2, retry: true, answer: { type: "index_set", correct: [1, 3], unit: "switch", feedback: fb("Yes, colour and table length do not matter.", "Not yet. Which details have nothing to do with the bulb?") } },
      { id: "solve", text: "What kind of circuit is it?", marks: 2, requires: "read", answer: { type: "text", accepted: ["closed circuit", "a closed circuit", "complete circuit"], feedback: fb("Right, a closed circuit.", "Not quite. The switch is closed.", "It is a closed circuit.") } },
    ],
    hint_ladder: [{ step: "solve", levels: ["Think about whether the path is complete."] }],
  },
  unscaffold_ladder: {
    title: "Why does the bulb not glow?",
    expected_answer: "The circuit is open, so there is a gap",
    play: { problem: "A bulb is joined to a cell by wires, with a switch that is open. Explain why the bulb does not glow." },
    steps: [
      { id: "final", text: "Pick the best explanation on your own.", marks: 3, answer: { type: "mcq", options: [{ id: "a", text: "The cell is the wrong colour" }, { id: "b", text: "The open switch leaves a gap, so the circuit is not complete" }, { id: "c", text: "Wires make light dim" }], correct: "b", feedback: fb("Solved alone. Well done.", "Not yet. Try the guided steps.") } },
      { id: "a", text: "What does an open switch do to the path?", marks: 1, show_if: { step: "final", correct: false }, answer: { type: "mcq", options: [{ id: "a", text: "Breaks it" }, { id: "b", text: "Completes it" }], correct: "a", feedback: fb("Yes, it breaks the path.", "An open switch is a gap.") } },
      { id: "b", text: "Can current flow round a broken path?", marks: 0.5, requires: "a", show_if: { step: "final", correct: false }, answer: { type: "mcq", options: [{ id: "a", text: "Yes" }, { id: "b", text: "No" }], correct: "b", feedback: fb("Right, it cannot.", "Current needs a complete path.") } },
      { id: "c", text: "So why does the bulb stay off?", marks: 0.5, requires: "b", show_if: { step: "final", correct: false }, answer: { type: "mcq", options: [{ id: "a", text: "No current flows" }, { id: "b", text: "The bulb is too big" }], correct: "a", feedback: fb("Yes, no current flows.", "Think about the gap.") } },
    ],
    hint_ladder: [{ step: "final", levels: ["Think about the switch.", "What does an open switch do to the path?"] }, { step: "a", levels: ["Picture the wire cut in the middle."] }],
  },
};
