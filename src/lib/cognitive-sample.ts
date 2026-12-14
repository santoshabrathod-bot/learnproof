// Sample report for the admin preview page: the blueprint's Class 10 Electricity test with invented marks,
// scored by the real engine (cog_compute) and rules (cog_diagnose). Not a real student.
import type { CogComparison, CogReport } from "@/lib/cognitive";

export const SAMPLE_REPORT: CogReport = {
  "identity": {
    "student_name": "Sample Student",
    "class_level": 10,
    "topic": "Electricity (sample test)",
    "subject": "Science (Physics)",
    "taken_on": "2026-12-14",
    "scoring_version": "cognitive-v1",
    "grade_band": "8-10"
  },
  "parameters": [
    {
      "code": "P1",
      "name": "Remembering Information (Recall)",
      "short_name": "Recall",
      "status": "scored",
      "raw": 84.38,
      "adjusted": null,
      "final": 84.38,
      "band": "mastered",
      "exposure": 3.2,
      "contributions": [
        {
          "exposure": 2.0,
          "question_id": "Q1"
        },
        {
          "exposure": 0.6,
          "question_id": "Q6"
        },
        {
          "exposure": 0.6,
          "question_id": "Q8"
        }
      ]
    },
    {
      "code": "P2",
      "name": "Understanding of Concepts (Concept Clarity)",
      "short_name": "Concept Clarity",
      "status": "scored",
      "raw": 51.79,
      "adjusted": null,
      "final": 51.79,
      "band": "emerging",
      "exposure": 5.6,
      "contributions": [
        {
          "exposure": 2.4,
          "question_id": "Q2"
        },
        {
          "exposure": 0.6,
          "question_id": "Q3"
        },
        {
          "exposure": 0.6,
          "question_id": "Q5"
        },
        {
          "exposure": 1.4,
          "question_id": "Q7"
        },
        {
          "exposure": 0.6,
          "question_id": "Q10"
        }
      ]
    },
    {
      "code": "P3",
      "name": "Logical Reasoning (Reasoning Strength)",
      "short_name": "Logical Reasoning",
      "status": "scored",
      "raw": 61.36,
      "adjusted": null,
      "final": 61.36,
      "band": "developing",
      "exposure": 4.4,
      "contributions": [
        {
          "exposure": 0.6,
          "question_id": "Q2"
        },
        {
          "exposure": 1.4,
          "question_id": "Q3"
        },
        {
          "exposure": 1.8,
          "question_id": "Q5"
        },
        {
          "exposure": 0.6,
          "question_id": "Q7"
        }
      ]
    },
    {
      "code": "P4",
      "name": "Application of Knowledge (Transfer)",
      "short_name": "Application",
      "status": "scored",
      "raw": 71.7,
      "adjusted": null,
      "final": 71.7,
      "band": "developing",
      "exposure": 5.3,
      "contributions": [
        {
          "exposure": 0.4,
          "question_id": "Q4"
        },
        {
          "exposure": 0.6,
          "question_id": "Q5"
        },
        {
          "exposure": 0.4,
          "question_id": "Q6"
        },
        {
          "exposure": 1.5,
          "question_id": "Q8"
        },
        {
          "exposure": 1.8,
          "question_id": "Q9"
        },
        {
          "exposure": 0.6,
          "question_id": "Q10"
        }
      ]
    },
    {
      "code": "P5",
      "name": "Extent of Understanding Question (Comprehension)",
      "short_name": "Comprehension",
      "status": "scored",
      "raw": 78.95,
      "adjusted": null,
      "final": 78.95,
      "band": "developing",
      "exposure": 3.8,
      "contributions": [
        {
          "exposure": 1.6,
          "question_id": "Q4"
        },
        {
          "exposure": 1.0,
          "question_id": "Q6"
        },
        {
          "exposure": 0.9,
          "question_id": "Q8"
        },
        {
          "exposure": 0.3,
          "question_id": "Q9"
        }
      ]
    },
    {
      "code": "P6",
      "name": "Independent Problem Solving",
      "short_name": "Independent Solving",
      "status": "scored",
      "raw": 33.33,
      "adjusted": 3.33,
      "final": 3.33,
      "band": "priority_focus",
      "exposure": 2.7,
      "contributions": [
        {
          "exposure": 0.9,
          "question_id": "Q9"
        },
        {
          "exposure": 1.8,
          "question_id": "Q10"
        }
      ]
    }
  ],
  "independence": {
    "scaffolded_avg": 100,
    "unscaffolded_avg": 0,
    "gap": 100
  },
  "indices": {
    "competency": {
      "value": 53.5,
      "status": "available",
      "missing": []
    },
    "foundation": {
      "value": 66.5,
      "status": "available",
      "missing": []
    }
  },
  "findings": [
    {
      "rule_code": "R2",
      "rule_version": 1,
      "name": "Rote recall alert",
      "meaning": "Strong memory for facts and formulas, weak conceptual why.",
      "inputs": {
        "P1": 84.38,
        "P2": 51.79
      },
      "remediation_parameters": [
        "P2"
      ]
    },
    {
      "rule_code": "R5",
      "rule_version": 1,
      "name": "Capable with guidance",
      "meaning": "Solves guided sub-parts accurately but needs to start the first step independently.",
      "inputs": {
        "P4": 71.7,
        "P6": 3.33
      },
      "remediation_parameters": [
        "P6"
      ]
    }
  ],
  "items": [
    {
      "position": 1,
      "prompt": "State Ohm's Law mathematically and define the SI unit of electrical resistance without using a formula symbol in your definition.",
      "archetype_code": "pure_recall",
      "archetype_name": "Pure recall",
      "max_marks": 2,
      "marks": 2,
      "vector": [
        1,
        0,
        0,
        0,
        0,
        0
      ],
      "scaffold_role": null,
      "expected_solution": null
    },
    {
      "position": 2,
      "prompt": "A student claims that electrons are consumed by the bulb, which is why the wire heats up. Identify the two scientific errors and explain what actually happens.",
      "archetype_code": "conceptual_trap",
      "archetype_name": "Conceptual trap (why is X false)",
      "max_marks": 3,
      "marks": 1,
      "vector": [
        0,
        0.8,
        0.2,
        0,
        0,
        0
      ],
      "scaffold_role": null,
      "expected_solution": null
    },
    {
      "position": 3,
      "prompt": "Assertion-reason: tungsten is used for lamp filaments because it has very low resistivity. Choose the correct option and justify in one sentence.",
      "archetype_code": "assertion_reasoning",
      "archetype_name": "Assertion and reasoning",
      "max_marks": 2,
      "marks": 1,
      "vector": [
        0,
        0.3,
        0.7,
        0,
        0,
        0
      ],
      "scaffold_role": null,
      "expected_solution": null
    },
    {
      "position": 4,
      "prompt": "A 1500 W geyser and three 40 W bulbs run on a 220 V supply. Without calculating, list the distractor values and the unit conversion needed.",
      "archetype_code": "noise_filtering",
      "archetype_name": "Noise-filtering prompt",
      "max_marks": 2,
      "marks": 2,
      "vector": [
        0,
        0,
        0,
        0.2,
        0.8,
        0
      ],
      "scaffold_role": null,
      "expected_solution": null
    },
    {
      "position": 5,
      "prompt": "Three 10 ohm coils (two in parallel, one in series). If the switch on one parallel coil is opened, what happens to the heat from the series coil?",
      "archetype_code": "assertion_reasoning",
      "archetype_name": "Assertion and reasoning",
      "max_marks": 3,
      "marks": 2,
      "vector": [
        0,
        0.2,
        0.6,
        0.2,
        0,
        0
      ],
      "scaffold_role": null,
      "expected_solution": null
    },
    {
      "position": 6,
      "prompt": "Draw the labelled circuit described in the passage, marking both switches.",
      "archetype_code": "case_transfer",
      "archetype_name": "Case-based transfer",
      "max_marks": 2,
      "marks": 1,
      "vector": [
        0.3,
        0,
        0,
        0.2,
        0.5,
        0
      ],
      "scaffold_role": null,
      "expected_solution": null
    },
    {
      "position": 7,
      "prompt": "Explain why the potential difference across two parallel coils is equal, even if one is replaced by a 30 ohm resistor.",
      "archetype_code": "conceptual_trap",
      "archetype_name": "Conceptual trap (why is X false)",
      "max_marks": 2,
      "marks": 2,
      "vector": [
        0,
        0.7,
        0.3,
        0,
        0,
        0
      ],
      "scaffold_role": null,
      "expected_solution": null
    },
    {
      "position": 8,
      "prompt": "With both switches closed, calculate the total current drawn from the 20 V source.",
      "archetype_code": "case_transfer",
      "archetype_name": "Case-based transfer",
      "max_marks": 3,
      "marks": 2,
      "vector": [
        0.2,
        0,
        0,
        0.5,
        0.3,
        0
      ],
      "scaffold_role": null,
      "expected_solution": null
    },
    {
      "position": 9,
      "prompt": "A copper wire of length 2 m is stretched to double its length. (a) Find its resistance (b) the new area (c) the new resistance.",
      "archetype_code": "scaffolded_multistep",
      "archetype_name": "Scaffolded multi-step problem",
      "max_marks": 3,
      "marks": 3,
      "vector": [
        0,
        0,
        0,
        0.6,
        0.1,
        0.3
      ],
      "scaffold_role": "scaffolded",
      "expected_solution": null
    },
    {
      "position": 10,
      "prompt": "A nichrome wire of 8 ohms is recast into a wire of half the radius. Across 12 V for one minute, how much heat is produced?",
      "archetype_code": "unscaffolded_synthesis",
      "archetype_name": "Unscaffolded multi-concept synthesis",
      "max_marks": 3,
      "marks": 0,
      "vector": [
        0,
        0.2,
        0,
        0.2,
        0,
        0.6
      ],
      "scaffold_role": "unscaffolded",
      "expected_solution": null
    }
  ],
  "plan": [
    {
      "title": "Faded worked examples",
      "instructions": "Practise NCERT Exemplar problems with Step 1 shown and the later steps blank, then remove Step 1 as well.",
      "duration_days": 21,
      "frequency": "2 problems, 3 days a week",
      "success_criterion": {
        "metric": "parameter_score",
        "min_gain": 10,
        "measured_by": "comparable_reassessment"
      },
      "parent_text": "Gradually removing the first step helps your child start problems alone.",
      "student_text": "Start with Step 1 given, then try with nothing given.",
      "template_review": "draft",
      "id": "p6_faded_examples",
      "parameter_code": "P6",
      "reason": "below_trigger",
      "status": "assigned",
      "assigned_on": "2026-12-20",
      "reassess_on": "2027-01-10",
      "baseline_score": 3.33
    },
    {
      "title": "10-minute stuck protocol",
      "instructions": "Do not look at the solution for 10 minutes. List the formulas that might fit and test one yourself.",
      "duration_days": 21,
      "frequency": "Every hard problem",
      "success_criterion": {
        "metric": "parameter_score",
        "min_gain": 10,
        "measured_by": "comparable_reassessment"
      },
      "parent_text": "Ten minutes of trying alone before checking the answer builds independence.",
      "student_text": "Follow the 10-minute stuck rule: list formulas that might fit and test one before checking.",
      "template_review": "draft",
      "id": "p6_stuck_protocol",
      "parameter_code": "P6",
      "reason": "below_trigger",
      "status": "assigned",
      "assigned_on": "2026-12-20",
      "reassess_on": "2027-01-10",
      "baseline_score": 3.33
    },
    {
      "title": "Feynman simplification",
      "instructions": "Explain one NCERT concept as if teaching a Class 4 child, without textbook jargon.",
      "duration_days": 14,
      "frequency": "One concept, 3 days a week",
      "success_criterion": {
        "metric": "parameter_score",
        "min_gain": 10,
        "measured_by": "comparable_reassessment"
      },
      "parent_text": "Ask your child to explain a topic in simple words, as if to a younger child.",
      "student_text": "Before solving exercises, ask: how would I explain this in simple words, without jargon?",
      "template_review": "draft",
      "id": "p2_feynman",
      "parameter_code": "P2",
      "reason": "R2",
      "status": "assigned",
      "assigned_on": "2026-12-20",
      "reassess_on": "2027-01-03",
      "baseline_score": 51.79
    },
    {
      "title": "NCERT in-text and Exemplar drills",
      "instructions": "Work through the NCERT Think and Discuss boxes and the conceptual MCQs in the Exemplar for the chapter.",
      "duration_days": 14,
      "frequency": "15 minutes, 4 days a week",
      "success_criterion": {
        "metric": "parameter_score",
        "min_gain": 10,
        "measured_by": "comparable_reassessment"
      },
      "parent_text": "Focus on the Think and Discuss activity boxes and Exemplar concept questions, not extra worksheets.",
      "student_text": "Do the Think and Discuss boxes and the Exemplar concept questions for this chapter.",
      "template_review": "draft",
      "id": "p2_ncert_in_text",
      "parameter_code": "P2",
      "reason": "R2",
      "status": "assigned",
      "assigned_on": "2026-12-20",
      "reassess_on": "2027-01-03",
      "baseline_score": 51.79
    }
  ]
};

// An invented earlier check, so the sample shows the progress block.
export const SAMPLE_COMPARISON: CogComparison = {
  comparable: true,
  reasons: [],
  coverage_match: 0.92,
  baseline_date: "2026-11-02",
  days_between: 42,
  changes: {
    P1: { status: "steady", from: 80, to: 84.38, change: 4.38 },
    P2: { status: "improved", from: 38, to: 51.79, change: 13.79 },
    P3: { status: "steady", from: 58, to: 61.36, change: 3.36 },
    P4: { status: "improved", from: 55, to: 71.7, change: 16.7 },
    P5: { status: "steady", from: 74, to: 78.95, change: 4.95 },
    P6: { status: "steady", from: 0, to: 3.33, change: 3.33 },
  },
};
