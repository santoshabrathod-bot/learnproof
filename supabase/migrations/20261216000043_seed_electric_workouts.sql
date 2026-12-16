-- Six draft practice workouts (one per type) for Class 7 Science, "Electric circuits and their components".
-- Written by Claude as drafts. They show a "draft, not yet reviewed" label until a teacher approves them.

do $seed$
declare v_topic uuid; v_id uuid;
begin
  select t.id into v_topic
  from public.topics t join public.chapters ch on ch.id = t.chapter_id join public.classes c on c.id = ch.class_id
  where c.level = 7 and ch.title = 'Electricity: Circuits and their Components' and t.title = 'Electric circuits and their components';
  if v_topic is null then return; end if;

  -- Sniper Mode (P5)
  insert into public.content_items (template_code, parameter_code, topic_id, difficulty, title)
  values ('sniper_mode', 'P5', v_topic, 'foundation', 'Toy torch: find the voltage') returning id into v_id;
  insert into public.content_versions (content_id, version, body, source, fingerprint) values (v_id, 1,
    $b${"play":{"parts":[{"t":"A toy torch uses "},{"t":"2 cells","pick":true},{"t":" of "},{"t":"1.5 V each","pick":true},{"t":" joined one after the other. Its case is "},{"t":"blue","pick":true},{"t":" and "},{"t":"12 cm long","pick":true},{"t":". "},{"t":"What total voltage do the cells give?","pick":true}],"units":["V","A","cells"]},"expected_answer":"3 V"}$b$::jsonb, 'ai', 'seed-ec-sniper-1');
  insert into public.content_rubrics (content_id, version, steps, hint_ladder) values (v_id, 1,
    $r$[{"id":"read","text":"Tap the parts that do not help, then pick the unit of the answer.","marks":2,"retry":true,"answer":{"type":"index_set","correct":[5,7],"unit":"V","feedback":{"right":"Clean reading. The colour and length do not change the voltage.","wrong":"Not quite yet. Which details have nothing to do with voltage? Then pick the unit voltage is measured in."}}},
      {"id":"solve","text":"What total voltage do the two cells give?","marks":2,"requires":"read","answer":{"type":"mcq","options":[{"id":"a","text":"3 V"},{"id":"b","text":"1.5 V"},{"id":"c","text":"0.75 V"}],"correct":"a","feedback":{"right":"Cells joined one after the other add up: 1.5 V + 1.5 V = 3 V.","wrong":"Cells joined one after the other add their voltages.","reveal":"1.5 V + 1.5 V = 3 V."}}}]$r$::jsonb, '[]'::jsonb);

  -- MythBuster (P2)
  insert into public.content_items (template_code, parameter_code, topic_id, difficulty, title)
  values ('mythbuster', 'P2', v_topic, 'foundation', 'Spot the glitch: one wire is enough') returning id into v_id;
  insert into public.content_versions (content_id, version, body, source, fingerprint) values (v_id, 1,
    $b${"play":{"parts":[{"t":"Kabir says: “"},{"t":"A bulb glows if it is joined to just one terminal of the cell","pick":true},{"t":", because the cell pushes electricity into the bulb","pick":true},{"t":".”"}]},"expected_answer":"The bulb needs a complete path from one terminal of the cell to the other"}$b$::jsonb, 'ai', 'seed-ec-myth-1');
  insert into public.content_rubrics (content_id, version, steps, hint_ladder) values (v_id, 1,
    $r$[{"id":"phrase","text":"Tap the phrase that is the glitch.","marks":1,"retry":true,"answer":{"type":"span","correct":"1","feedback":{"right":"That is the faulty idea.","wrong":"Look again at what Kabir says about how many terminals are joined."}}},
      {"id":"reason","text":"Why is that wrong?","marks":1,"requires":"phrase","retry":true,"answer":{"type":"mcq","options":[{"id":"a","text":"The current needs a complete path from one terminal of the cell, through the bulb, to the other terminal"},{"id":"b","text":"A bulb needs two cells to glow"},{"id":"c","text":"A bulb only glows in the dark"}],"correct":"a","feedback":{"right":"Yes. Without a complete path, nothing flows.","wrong":"Think about what a circuit needs for current to keep flowing."}}},
      {"id":"patch","text":"Patch the glitch: what must Kabir do so the bulb glows?","marks":1,"requires":"reason","answer":{"type":"mcq","options":[{"id":"a","text":"Join the other end of the bulb back to the other terminal of the cell"},{"id":"b","text":"Use a longer wire on the same terminal"},{"id":"c","text":"Cover the bulb"}],"correct":"a","feedback":{"right":"Glitch patched. The circuit is now complete.","wrong":"The path must go from one terminal, through the bulb, and back to the other terminal."}}}]$r$::jsonb, '[]'::jsonb);

  -- Domino Chain (P3)
  insert into public.content_items (template_code, parameter_code, topic_id, difficulty, title)
  values ('domino_chain', 'P3', v_topic, 'foundation', 'Domino chain: make a bulb glow') returning id into v_id;
  insert into public.content_versions (content_id, version, body, source, fingerprint) values (v_id, 1,
    $b${"play":{"problem":"You have a cell, a switch, a bulb and three wires. Build the chain of steps that makes the bulb glow."},"expected_answer":"Join cell, switch and bulb in a loop, then close the switch"}$b$::jsonb, 'ai', 'seed-ec-domino-1');
  insert into public.content_rubrics (content_id, version, steps, hint_ladder) values (v_id, 1,
    $r$[{"id":"chain","text":"Put the tiles in the right order, first step at the top.","marks":3,"retry":true,"answer":{"type":"order","options":[{"id":"t4","text":"Join the bulb back to the other terminal of the cell"},{"id":"t2","text":"Join one terminal of the cell to the switch with a wire"},{"id":"t5","text":"Close the switch: the circuit is complete and the bulb glows"},{"id":"t1","text":"Place the cell, switch and bulb in a row"},{"id":"t3","text":"Join the switch to the bulb with a wire"}],"correct":["t1","t2","t3","t4","t5"],"feedback":{"right":"The chain holds. Every step leads to the next.","wrong":"The chain breaks. Check which step must come before the one that uses it."}}},
      {"id":"why","text":"Why does the bulb glow only after the last step?","marks":1,"requires":"chain","retry":true,"answer":{"type":"mcq","options":[{"id":"a","text":"Current flows only when the circuit is closed and complete"},{"id":"b","text":"The switch makes the cell stronger"},{"id":"c","text":"The wires only work after a minute"}],"correct":"a","feedback":{"right":"Yes. A closed circuit lets the current flow.","wrong":"Think about what closing the switch does to the path."}}}]$r$::jsonb,
    '[{"step":"chain","levels":["Parts must be placed before they are joined.","The bulb is joined back to the cell last, just before the switch is closed."]}]'::jsonb);

  -- Brain Dump (P1)
  insert into public.content_items (template_code, parameter_code, topic_id, difficulty, title)
  values ('brain_dump', 'P1', v_topic, 'foundation', '60-second brain dump: electric circuits') returning id into v_id;
  insert into public.content_versions (content_id, version, body, source, fingerprint) values (v_id, 1,
    $b${"play":{"problem":"You have 60 seconds. Without looking anywhere, type every word you remember about electric circuits. Separate them with commas."},"timer_seconds":60,"expected_answer":"cell, bulb, switch, wire, terminal, closed circuit"}$b$::jsonb, 'ai', 'seed-ec-dump-1');
  insert into public.content_rubrics (content_id, version, steps, hint_ladder) values (v_id, 1,
    $r$[{"id":"dump","text":"Type what you remember. Use commas between items.","marks":4,"answer":{"type":"recall","pass":0.6,"groups":[["cell","battery"],["bulb","filament"],["switch"],["wire","wires"],["terminal","terminals","positive","negative"],["closed circuit","open circuit","complete circuit","circuit"]],"feedback":{"right":"Strong recall. Most of the key words came back.","wrong":"Some key words did not come back yet. They are listed so you can see them once, then try again another day."}}}]$r$::jsonb, '[]'::jsonb);

  -- Mission Simulator (P4)
  insert into public.content_items (template_code, parameter_code, topic_id, difficulty, title)
  values ('mission_simulator', 'P4', v_topic, 'challenge', 'Mission: the torch that will not light') returning id into v_id;
  insert into public.content_versions (content_id, version, body, source, fingerprint) values (v_id, 1,
    $b${"play":{"problem":"Your torch has a new cell and a bulb that works in another torch. The switch is ON but the bulb does not glow. You must find the fault."},"expected_answer":"A break in the path, such as a loose wire end"}$b$::jsonb, 'ai', 'seed-ec-mission-1');
  insert into public.content_rubrics (content_id, version, steps, hint_ladder) values (v_id, 1,
    $r$[{"id":"plan","text":"What will you check first?","marks":2,"answer":{"type":"mcq","options":[{"id":"a","credit":1,"text":"Look for a loose or broken wire, or a gap in the path","feedback":"Right. The cell and bulb are fine, so a break in the path is the likely fault."},{"id":"b","credit":0,"text":"Buy a new bulb","feedback":"The bulb already works in another torch, so it is not the likely fault."},{"id":"c","credit":0,"text":"Buy a new cell","feedback":"The cell is new, so it is not the likely fault."}]}},
      {"id":"fix","text":"You find a wire end not touching the terminal. What do you do?","marks":2,"show_if":{"step":"plan","chose":"a"},"answer":{"type":"mcq","options":[{"id":"a","text":"Press it firmly onto the terminal to complete the path"},{"id":"b","text":"Add a second switch"},{"id":"c","text":"Paint the wire"}],"correct":"a","feedback":{"right":"The path is complete again. The bulb glows.","wrong":"The wire must touch the terminal so current can flow through it."}}},
      {"id":"sense","text":"Check: the bulb works in another torch and the cell is new. Is the bulb or the cell the problem?","marks":1,"show_if":{"step":"plan","chose":["b","c"]},"retry":true,"answer":{"type":"mcq","options":[{"id":"x","credit":1,"text":"Probably not, so look for a break in the path","feedback":"Yes. A break in the path is the likely fault."},{"id":"y","credit":0,"text":"Yes, one of them must be faulty","feedback":"Both were checked. Look at how things are joined."}]}},
      {"id":"fix2","text":"You find a wire end not touching the terminal. What do you do?","marks":1,"show_if":{"step":"plan","chose":["b","c"]},"requires":"sense","answer":{"type":"mcq","options":[{"id":"a","text":"Press it firmly onto the terminal to complete the path"},{"id":"b","text":"Add a second switch"},{"id":"c","text":"Paint the wire"}],"correct":"a","feedback":{"right":"The path is complete again. The bulb glows.","wrong":"The wire must touch the terminal so current can flow through it."}}}]$r$::jsonb, '[]'::jsonb);

  -- Un-Scaffold Ladder (P6)
  insert into public.content_items (template_code, parameter_code, topic_id, difficulty, title)
  values ('unscaffold_ladder', 'P6', v_topic, 'challenge', 'Fill the gap in the circuit') returning id into v_id;
  insert into public.content_versions (content_id, version, body, source, fingerprint) values (v_id, 1,
    $b${"play":{"problem":"A circuit has a gap. You have an iron nail, a rubber eraser, a copper wire and a plastic scale. Which two can you place in the gap so the bulb glows?"},"expected_answer":"The iron nail and the copper wire"}$b$::jsonb, 'ai', 'seed-ec-ladder-1');
  insert into public.content_rubrics (content_id, version, steps, hint_ladder) values (v_id, 1,
    $r$[{"id":"final","text":"Try it on your own. Choose your answer.","marks":3,"answer":{"type":"mcq","options":[{"id":"a","text":"Rubber eraser and plastic scale"},{"id":"b","text":"Iron nail and copper wire"},{"id":"c","text":"Iron nail and rubber eraser"}],"correct":"b","feedback":{"right":"Solved on your own.","wrong":"Not yet. The steps are now open, one at a time, with hints."}}},
      {"id":"a","text":"Is a rubber eraser a conductor or an insulator?","marks":1,"show_if":{"step":"final","correct":false},"answer":{"type":"mcq","options":[{"id":"a","text":"Conductor"},{"id":"b","text":"Insulator"}],"correct":"b","feedback":{"right":"Right. Rubber does not let current pass.","wrong":"Rubber is used to cover wires to stop current passing.","reveal":"A rubber eraser is an insulator."}}},
      {"id":"b","text":"Is an iron nail a conductor or an insulator?","marks":0.5,"show_if":{"step":"final","correct":false},"requires":"a","answer":{"type":"mcq","options":[{"id":"a","text":"Conductor"},{"id":"b","text":"Insulator"}],"correct":"a","feedback":{"right":"Right. Metals let current pass.","wrong":"Iron is a metal, and metals let current pass.","reveal":"An iron nail is a conductor."}}},
      {"id":"c","text":"So which two things can fill the gap?","marks":0.5,"show_if":{"step":"final","correct":false},"requires":"b","answer":{"type":"mcq","options":[{"id":"a","text":"Rubber eraser and plastic scale"},{"id":"b","text":"Iron nail and copper wire"},{"id":"c","text":"Iron nail and rubber eraser"}],"correct":"b","feedback":{"right":"Right. Both are conductors.","wrong":"Choose the two conductors.","reveal":"The iron nail and the copper wire are both conductors."}}}]$r$::jsonb,
    '[{"step":"final","levels":["Only some materials let current pass.","Metals are conductors; rubber and plastic are insulators."]},{"step":"a","levels":["Think about what covers electric wires."]},{"step":"b","levels":["Is iron a metal?"]},{"step":"c","levels":["Pick the two that are conductors."]}]'::jsonb);
end $seed$;
