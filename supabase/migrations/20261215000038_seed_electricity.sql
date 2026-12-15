-- LearnProof · 0038 draft question bank: Class 7 Science, "Electric circuits and their components".
-- Written by Claude as a first draft. Every question is status 'draft' until a
-- science teacher reviews it; reports built from drafts carry a notice.
-- Two questions per dimension, all multiple choice, with worked solutions and
-- explanations of each wrong option. Voltages assume 1.5 V cells.

do $$
declare
  v_topic uuid;
  v_q uuid;
begin
  select t.id into v_topic
  from public.topics t
  join public.chapters ch on ch.id = t.chapter_id
  join public.classes c on c.id = ch.class_id
  where c.level = 7 and ch.title = 'Electricity: Circuits and their Components'
    and t.title = 'Electric circuits and their components';
  if v_topic is null then raise exception 'electricity topic not found'; end if;

  insert into public.misconceptions (topic_id, code, title, description) values
    (v_topic, 'ec_one_wire', 'Thinks one wire is enough',
     'Believes a bulb can glow when joined to only one terminal of the cell.'),
    (v_topic, 'ec_switch_closed_off', 'Mixes up open and closed switch',
     'Thinks a closed switch breaks the circuit, or that an open switch lets current flow.'),
    (v_topic, 'ec_battery_single', 'Treats a cell and a battery as the same',
     'Does not see that a battery is two or more cells joined together, or that cells add their voltage.'),
    (v_topic, 'ec_current_used_up', 'Thinks the bulb uses up the current',
     'Believes current is consumed by the bulb so none returns to the cell.'),
    (v_topic, 'ec_polarity_ignored', 'Ignores the + and − ends of cells',
     'Believes cells can be joined in any direction and still add up.'),
    (v_topic, 'ec_loop_not_needed', 'Thinks the loop need not be complete',
     'Believes current can flow even when a part of the loop is missing.');

  -- 1. recall
  insert into public.questions (topic_id, dimension, difficulty, qtype, prompt, options, authored_by)
  values (v_topic, 'recall', 1, 'mcq', 'Which part of a simple circuit gives the electrical energy?',
    '[{"id":"a","text":"Switch"},{"id":"b","text":"Bulb"},{"id":"c","text":"Cell"},{"id":"d","text":"Connecting wire"}]',
    'claude_draft') returning id into v_q;
  insert into public.question_keys (question_id, correct, wrong_answers, explanation, solution_steps, mistake_explanations)
  values (v_q, 'c', '{}',
    'A cell is the source of electrical energy.',
    $j$[{"title":"Name the job of each part","text":"The cell gives energy, the wires carry it, the switch turns the flow on or off, and the bulb changes it into light."},{"title":"Pick the source","text":"The part that gives the energy is the cell."}]$j$::jsonb,
    $j${"a":"A switch only opens or closes the circuit. It does not give energy.","b":"A bulb uses the energy and changes it into light and heat. It does not supply it.","d":"A wire only carries the electricity from one part to another."}$j$::jsonb);

  -- 2. recall
  insert into public.questions (topic_id, dimension, difficulty, qtype, prompt, options, authored_by)
  values (v_topic, 'recall', 1, 'mcq', 'A battery is:',
    '[{"id":"a","text":"Another name for a single cell"},{"id":"b","text":"Two or more cells joined together"},{"id":"c","text":"A kind of bulb"},{"id":"d","text":"A switch for cells"}]',
    'claude_draft') returning id into v_q;
  insert into public.question_keys (question_id, correct, wrong_answers, explanation, solution_steps, mistake_explanations)
  values (v_q, 'b', '{"a":"ec_battery_single"}',
    'A battery is two or more cells connected together.',
    $j$[{"title":"Recall the meaning","text":"One cell is a cell. When two or more cells are joined, the group is called a battery."}]$j$::jsonb,
    $j${"a":"A single cell is just a cell. A battery has two or more cells joined together.","c":"A bulb gives light. A battery is a group of cells.","d":"A switch opens or closes a circuit. It is not a battery."}$j$::jsonb);

  -- 3. concept clarity
  insert into public.questions (topic_id, dimension, difficulty, qtype, prompt, options, authored_by)
  values (v_topic, 'concept_clarity', 1, 'mcq', 'For a bulb to glow, the electric circuit must be:',
    '[{"id":"a","text":"Open, with a gap in it"},{"id":"b","text":"Closed, with no gap in it"},{"id":"c","text":"Made without any cell"},{"id":"d","text":"Made with a switch that is pressed off"}]',
    'claude_draft') returning id into v_q;
  insert into public.question_keys (question_id, correct, wrong_answers, explanation, solution_steps, mistake_explanations)
  values (v_q, 'b', '{"a":"ec_switch_closed_off"}',
    'Current flows only round a closed circuit with no gaps.',
    $j$[{"title":"Think of the path","text":"Electric current needs a complete path from one end of the cell, through the parts, back to the other end."},{"title":"Decide","text":"A complete path with no gap is a closed circuit, so the bulb glows."}]$j$::jsonb,
    $j${"a":"A gap breaks the path. In an open circuit the current stops and the bulb does not glow.","c":"Without a cell there is no electrical energy to make the bulb glow.","d":"If the switch is off, the circuit has a gap and the bulb stays off."}$j$::jsonb);

  -- 4. concept clarity
  insert into public.questions (topic_id, dimension, difficulty, qtype, prompt, options, authored_by)
  values (v_topic, 'concept_clarity', 2, 'mcq', 'What does closing (switching on) a switch do?',
    '[{"id":"a","text":"It joins the gap, so the current can flow round the circuit"},{"id":"b","text":"It makes a gap, so the current stops"},{"id":"c","text":"It makes the cell stronger"},{"id":"d","text":"It takes the cell out of the circuit"}]',
    'claude_draft') returning id into v_q;
  insert into public.question_keys (question_id, correct, wrong_answers, explanation, solution_steps, mistake_explanations)
  values (v_q, 'a', '{"b":"ec_switch_closed_off"}',
    'Closing a switch completes the circuit.',
    $j$[{"title":"What a switch is","text":"A switch is a gap that can be joined or broken."},{"title":"Closed means joined","text":"When it is closed, the gap is joined, the circuit is complete and current flows."}]$j$::jsonb,
    $j${"b":"Making a gap is what opening a switch does. Closing joins the gap.","c":"A switch does not change how strong the cell is.","d":"A switch does not remove the cell. It only joins or breaks the path."}$j$::jsonb);

  -- 5. comprehension
  insert into public.questions (topic_id, dimension, difficulty, qtype, prompt, options, authored_by)
  values (v_topic, 'comprehension', 1, 'mcq',
    'Asha joins a wire from the positive end of a cell to a bulb. Nothing else is joined. The bulb does not glow. Why?',
    '[{"id":"a","text":"The bulb is faulty, because one wire is enough for any bulb"},{"id":"b","text":"There is no path from the bulb back to the negative end of the cell"},{"id":"c","text":"The bulb needs two switches"},{"id":"d","text":"Wires cannot carry electricity"}]',
    'claude_draft') returning id into v_q;
  insert into public.question_keys (question_id, correct, wrong_answers, explanation, solution_steps, mistake_explanations)
  values (v_q, 'b', '{"a":"ec_one_wire"}',
    'The circuit is not complete without a return path to the negative end.',
    $j$[{"title":"Read what is joined","text":"Only the positive end of the cell is joined to the bulb."},{"title":"Look for the full loop","text":"A closed circuit needs a path from the positive end, through the bulb, and back to the negative end."},{"title":"Conclude","text":"The return path is missing, so the circuit is open and the bulb stays off."}]$j$::jsonb,
    $j${"a":"One wire is not enough. The bulb needs a path both to and from the cell.","c":"A bulb does not need switches to glow. It needs a complete circuit.","d":"Wires carry electricity well. The problem is the missing second connection."}$j$::jsonb);

  -- 6. comprehension
  insert into public.questions (topic_id, dimension, difficulty, qtype, prompt, options, authored_by)
  values (v_topic, 'comprehension', 2, 'mcq',
    'A torch has a cell, a bulb and a switch. Pressing the switch makes the bulb glow, and releasing it puts the bulb off. What does pressing the switch do?',
    '[{"id":"a","text":"It makes a gap in the circuit"},{"id":"b","text":"It closes the circuit so the current can flow"},{"id":"c","text":"It makes the cell stronger"},{"id":"d","text":"It adds a second bulb"}]',
    'claude_draft') returning id into v_q;
  insert into public.question_keys (question_id, correct, wrong_answers, explanation, solution_steps, mistake_explanations)
  values (v_q, 'b', '{"a":"ec_switch_closed_off"}',
    'Pressing joins the gap and closes the circuit.',
    $j$[{"title":"Use the clue","text":"The bulb glows only while the switch is pressed."},{"title":"Link it to the circuit","text":"The bulb glows only when current flows, so pressing must close the circuit."}]$j$::jsonb,
    $j${"a":"A gap would stop the current and the bulb would go off, not on.","c":"The switch does not change the cell.","d":"Nothing is added. The same bulb glows."}$j$::jsonb);

  -- 7. reasoning
  insert into public.questions (topic_id, dimension, difficulty, qtype, prompt, options, authored_by)
  values (v_topic, 'reasoning', 2, 'mcq',
    'A student says: "The bulb uses up the current, so no current comes back to the cell." Which statement is best?',
    '[{"id":"a","text":"Correct, because the bulb consumes the current"},{"id":"b","text":"Not correct: the circuit stays a complete loop, and the bulb only changes electrical energy into light and heat"},{"id":"c","text":"Correct, because the wire near the cell has less current"},{"id":"d","text":"Not correct, because bulbs do not need current"}]',
    'claude_draft') returning id into v_q;
  insert into public.question_keys (question_id, correct, wrong_answers, explanation, solution_steps, mistake_explanations)
  values (v_q, 'b', '{"a":"ec_current_used_up","c":"ec_current_used_up"}',
    'The bulb changes energy; the current flows round the whole loop.',
    $j$[{"title":"Separate current from energy","text":"Current is the flow round the loop. Energy is what the cell gives and the bulb changes."},{"title":"Check the claim","text":"The bulb changes electrical energy into light and heat, but the loop stays complete."}]$j$::jsonb,
    $j${"a":"The bulb uses electrical energy, not the flow itself. The circuit is still a complete loop.","c":"The current does not get less along the wire in a simple circuit.","d":"A bulb needs current to glow."}$j$::jsonb);

  -- 8. reasoning
  insert into public.questions (topic_id, dimension, difficulty, qtype, prompt, options, authored_by)
  values (v_topic, 'reasoning', 3, 'mcq',
    'A bulb is joined to a cell and a switch, and it does not glow. Which of these is NOT a possible reason?',
    '[{"id":"a","text":"The cell has run out"},{"id":"b","text":"The thin wire (filament) inside the bulb is broken"},{"id":"c","text":"A connecting wire is loose"},{"id":"d","text":"The switch is closed"}]',
    'claude_draft') returning id into v_q;
  insert into public.question_keys (question_id, correct, wrong_answers, explanation, solution_steps, mistake_explanations)
  values (v_q, 'd', '{}',
    'A closed switch helps the bulb glow, so it cannot be the reason it stays off.',
    $j$[{"title":"Test each reason","text":"A dead cell, a broken filament or a loose wire would each stop the current."},{"title":"Spot the odd one out","text":"A closed switch completes the circuit, so it is the one that cannot stop the bulb."}]$j$::jsonb,
    $j${"a":"A cell that has run out gives no energy, so the bulb will not glow. It is a possible reason.","b":"A broken filament breaks the path inside the bulb. It is a possible reason.","c":"A loose wire makes a gap. It is a possible reason."}$j$::jsonb);

  -- 9. application
  insert into public.questions (topic_id, dimension, difficulty, qtype, prompt, options, authored_by)
  values (v_topic, 'application', 2, 'mcq',
    'Which way of joining will make a bulb glow with one cell and two wires?',
    '[{"id":"a","text":"Both wires joined to the positive end of the cell"},{"id":"b","text":"One wire from the positive end to one contact of the bulb, and one wire from the negative end to the other contact"},{"id":"c","text":"One wire from the positive end to the bulb, and nothing else"},{"id":"d","text":"Both wires from the bulb to a switch that is open"}]',
    'claude_draft') returning id into v_q;
  insert into public.question_keys (question_id, correct, wrong_answers, explanation, solution_steps, mistake_explanations)
  values (v_q, 'b', '{"c":"ec_one_wire","d":"ec_switch_closed_off","a":"ec_loop_not_needed"}',
    'The bulb must be joined to both ends of the cell to make a closed loop.',
    $j$[{"title":"Need a complete loop","text":"The path must go from the positive end, through the bulb, back to the negative end."},{"title":"Check each option","text":"Only one option joins the bulb to both ends of the cell with no gap."}]$j$::jsonb,
    $j${"a":"Both wires on the positive end never reach the negative end, so there is no loop.","c":"One wire gives only half a path. The bulb needs a return to the negative end.","d":"An open switch leaves a gap, so no current flows."}$j$::jsonb);

  -- 10. application
  insert into public.questions (topic_id, dimension, difficulty, qtype, prompt, options, authored_by)
  values (v_topic, 'application', 3, 'mcq',
    'A torch needs two cells. How should they be placed so that they work together?',
    '[{"id":"a","text":"Positive end of one touching the positive end of the other"},{"id":"b","text":"Positive end of one touching the negative end of the other, end to end"},{"id":"c","text":"Side by side, not touching"},{"id":"d","text":"In any direction; it makes no difference"}]',
    'claude_draft') returning id into v_q;
  insert into public.question_keys (question_id, correct, wrong_answers, explanation, solution_steps, mistake_explanations)
  values (v_q, 'b', '{"a":"ec_polarity_ignored","d":"ec_polarity_ignored"}',
    'Cells are joined positive to negative, end to end.',
    $j$[{"title":"Recall how a battery is made","text":"Cells in a battery are joined end to end, with the positive end of one touching the negative end of the next."},{"title":"Choose","text":"That is the arrangement in option b."}]$j$::jsonb,
    $j${"a":"Joining two positive ends works against each other. The cells do not add up.","c":"Cells that do not touch are not joined in a circuit.","d":"Direction matters. The ends must be joined positive to negative."}$j$::jsonb);

  -- 11. independent execution
  insert into public.questions (topic_id, dimension, difficulty, qtype, prompt, options, authored_by)
  values (v_topic, 'independent_execution', 2, 'mcq',
    'Three 1.5 V cells are joined end to end (positive to negative) to make a battery. What is the voltage of the battery?',
    '[{"id":"a","text":"1.5 V"},{"id":"b","text":"3 V"},{"id":"c","text":"4.5 V"},{"id":"d","text":"0.5 V"}]',
    'claude_draft') returning id into v_q;
  insert into public.question_keys (question_id, correct, wrong_answers, explanation, solution_steps, mistake_explanations)
  values (v_q, 'c', '{"a":"ec_battery_single"}',
    'Cells joined end to end add their voltages: 3 × 1.5 V = 4.5 V.',
    $j$[{"title":"Cells end to end add up","text":"When cells are joined positive to negative, their voltages add."},{"title":"Add","text":"1.5 V + 1.5 V + 1.5 V = 4.5 V."}]$j$::jsonb,
    $j${"a":"1.5 V is the voltage of one cell. Three cells joined end to end give more.","b":"3 V is the voltage of two cells. There are three cells here.","d":"0.5 V comes from dividing 1.5 V by 3. Joined cells add, they do not share."}$j$::jsonb);

  -- 12. independent execution
  insert into public.questions (topic_id, dimension, difficulty, qtype, prompt, options, authored_by)
  values (v_topic, 'independent_execution', 3, 'mcq',
    'A circuit has a cell, a closed switch and a bulb that is glowing. The bulb is then taken out of its holder. What happens?',
    '[{"id":"a","text":"Nothing changes, because the switch is still closed"},{"id":"b","text":"The circuit becomes open and the current stops"},{"id":"c","text":"The circuit becomes closed and the cell gets charged"},{"id":"d","text":"A second bulb lights up"}]',
    'claude_draft') returning id into v_q;
  insert into public.question_keys (question_id, correct, wrong_answers, explanation, solution_steps, mistake_explanations)
  values (v_q, 'b', '{"a":"ec_loop_not_needed"}',
    'Removing the bulb leaves a gap in the loop.',
    $j$[{"title":"Picture the loop","text":"The bulb is part of the path round the circuit."},{"title":"Take it out","text":"Removing the bulb leaves a gap, even though the switch is closed."},{"title":"Conclude","text":"The circuit is open, so the current stops."}]$j$::jsonb,
    $j${"a":"A closed switch is not enough. Every part of the loop must be in place.","c":"Removing a part never closes a circuit, and the cell does not get charged.","d":"There is no second bulb in this circuit."}$j$::jsonb);
end $$;
