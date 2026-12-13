-- LearnProof Phase 2 · 0010 pilot question bank: Class 7 Maths, "Multiplying two fractions".
-- Written by Claude as a first draft. Every question is status 'draft' until a
-- teacher reviews it; the app shows a notice on any report that used drafts.
-- Two questions per dimension. Answers were checked by hand:
--   2/3 x 3/4 = 1/2   3/5 x 1/3 = 1/5   2/5 x 3/7 = 6/35   3/4 x 8/9 = 2/3

do $$
declare
  v_topic uuid;
  v_q uuid;
begin
  select t.id into v_topic
  from public.topics t
  join public.chapters ch on ch.id = t.chapter_id
  join public.classes c on c.id = ch.class_id
  where c.level = 7 and ch.title = 'Working with Fractions' and t.title = 'Multiplying two fractions';
  if v_topic is null then raise exception 'pilot topic not found'; end if;

  insert into public.misconceptions (topic_id, code, title, description) values
    (v_topic, 'mf_add_instead', 'Adds instead of multiplying',
     'Adds the numerators and the denominators, or adds the fractions, when asked to multiply.'),
    (v_topic, 'mf_invert_wrong', 'Divides instead of multiplying',
     'Flips one fraction, or divides, when asked to multiply.'),
    (v_topic, 'mf_common_denominator', 'Thinks a common denominator is needed',
     'Believes fractions must have equal denominators before they can be multiplied.'),
    (v_topic, 'mf_multiply_makes_bigger', 'Believes multiplying always makes a number bigger',
     'Expects the product to be larger than both numbers, even when one fraction is less than 1.'),
    (v_topic, 'mf_of_means_subtract', 'Reads "of" as take away',
     'Treats "a fraction of an amount" as subtraction instead of multiplication.');

  -- Each block inserts a question and its key.
  -- 1. recall
  insert into public.questions (topic_id, dimension, difficulty, qtype, prompt, options, authored_by)
  values (v_topic, 'recall', 1, 'mcq', 'To multiply two fractions, you:',
    '[{"id":"a","text":"Add the numerators and add the denominators"},{"id":"b","text":"Make the denominators equal, then multiply the numerators"},{"id":"c","text":"Flip the second fraction, then multiply"},{"id":"d","text":"Multiply the numerators together and multiply the denominators together"}]',
    'claude_draft') returning id into v_q;
  insert into public.question_keys values (v_q, 'd',
    '{"a":"mf_add_instead","b":"mf_common_denominator","c":"mf_invert_wrong"}',
    'Numerator times numerator, denominator times denominator. No common denominator is needed.');

  -- 2. recall
  insert into public.questions (topic_id, dimension, difficulty, qtype, prompt, options, authored_by)
  values (v_topic, 'recall', 1, 'mcq', 'Multiplying any fraction by 1 gives:',
    '[{"id":"a","text":"Zero"},{"id":"b","text":"One"},{"id":"c","text":"The same fraction"},{"id":"d","text":"The reciprocal of the fraction"}]',
    'claude_draft') returning id into v_q;
  insert into public.question_keys values (v_q, 'c', '{}', 'One is the multiplicative identity, so the fraction is unchanged.');

  -- 3. concept clarity
  insert into public.questions (topic_id, dimension, difficulty, qtype, prompt, options, authored_by)
  values (v_topic, 'concept_clarity', 1, 'mcq', 'What does 1/2 × 1/4 mean?',
    '[{"id":"a","text":"A half of a quarter"},{"id":"b","text":"A half plus a quarter"},{"id":"c","text":"A quarter divided by a half"},{"id":"d","text":"Two quarters"}]',
    'claude_draft') returning id into v_q;
  insert into public.question_keys values (v_q, 'a',
    '{"b":"mf_add_instead","c":"mf_invert_wrong"}',
    'Multiplying by a fraction means taking that part of the amount: a half of a quarter is an eighth.');

  -- 4. concept clarity
  insert into public.questions (topic_id, dimension, difficulty, qtype, prompt, options, authored_by)
  values (v_topic, 'concept_clarity', 2, 'mcq',
    'A rectangle is split into 3 equal columns and 2 equal rows, making 6 equal pieces. One piece is shaded. Which statement shows the shaded part of the whole rectangle?',
    '[{"id":"a","text":"1/3 + 1/2 = 5/6"},{"id":"b","text":"1/3 × 1/2 = 1/6"},{"id":"c","text":"1/3 × 1/2 = 2/5"},{"id":"d","text":"1/3 ÷ 1/2 = 2/3"}]',
    'claude_draft') returning id into v_q;
  insert into public.question_keys values (v_q, 'b',
    '{"a":"mf_add_instead","c":"mf_add_instead","d":"mf_invert_wrong"}',
    'One of 3 columns and one of 2 rows gives one piece out of 6.');

  -- 5. comprehension
  insert into public.questions (topic_id, dimension, difficulty, qtype, prompt, options, authored_by)
  values (v_topic, 'comprehension', 1, 'mcq',
    'Ravi has 3/4 of a pizza. He eats 1/2 of what he has. Which expression gives the part of the whole pizza that he ate?',
    '[{"id":"a","text":"3/4 − 1/2"},{"id":"b","text":"3/4 + 1/2"},{"id":"c","text":"3/4 ÷ 1/2"},{"id":"d","text":"1/2 × 3/4"}]',
    'claude_draft') returning id into v_q;
  insert into public.question_keys values (v_q, 'd',
    '{"a":"mf_of_means_subtract","b":"mf_add_instead","c":"mf_invert_wrong"}',
    '"Half of what he has" is 1/2 × 3/4.');

  -- 6. comprehension
  insert into public.questions (topic_id, dimension, difficulty, qtype, prompt, options, authored_by)
  values (v_topic, 'comprehension', 2, 'mcq',
    'In "3/4 of 2/3", the word "of" tells us to:',
    '[{"id":"a","text":"Add"},{"id":"b","text":"Subtract"},{"id":"c","text":"Multiply"},{"id":"d","text":"Divide"}]',
    'claude_draft') returning id into v_q;
  insert into public.question_keys values (v_q, 'c',
    '{"a":"mf_add_instead","b":"mf_of_means_subtract","d":"mf_invert_wrong"}',
    'A fraction "of" an amount means multiply.');

  -- 7. reasoning
  insert into public.questions (topic_id, dimension, difficulty, qtype, prompt, options, authored_by)
  values (v_topic, 'reasoning', 2, 'mcq',
    '3/4 is multiplied by 2/3. Compared with 3/4, the product is:',
    '[{"id":"a","text":"Smaller, because 2/3 is less than 1"},{"id":"b","text":"Larger, because multiplying makes numbers bigger"},{"id":"c","text":"Exactly the same"},{"id":"d","text":"Impossible to tell without calculating"}]',
    'claude_draft') returning id into v_q;
  insert into public.question_keys values (v_q, 'a',
    '{"b":"mf_multiply_makes_bigger"}',
    'Multiplying by a number less than 1 makes the result smaller.');

  -- 8. reasoning
  insert into public.questions (topic_id, dimension, difficulty, qtype, prompt, options, authored_by)
  values (v_topic, 'reasoning', 3, 'mcq',
    'Without calculating, which product is greater than 5/6?',
    '[{"id":"a","text":"5/6 × 3/4"},{"id":"b","text":"5/6 × 1/2"},{"id":"c","text":"5/6 × 3/2"},{"id":"d","text":"5/6 × 2/3"}]',
    'claude_draft') returning id into v_q;
  insert into public.question_keys values (v_q, 'c',
    '{"a":"mf_multiply_makes_bigger","b":"mf_multiply_makes_bigger","d":"mf_multiply_makes_bigger"}',
    'Only multiplying by a number greater than 1 (3/2) makes 5/6 larger.');

  -- 9. application
  insert into public.questions (topic_id, dimension, difficulty, qtype, prompt, options, authored_by)
  values (v_topic, 'application', 2, 'mcq',
    'A ribbon is 2/3 m long. Meera uses 3/4 of it. How many metres of ribbon does she use?',
    '[{"id":"a","text":"17/12 m"},{"id":"b","text":"1/2 m"},{"id":"c","text":"8/9 m"},{"id":"d","text":"5/7 m"}]',
    'claude_draft') returning id into v_q;
  insert into public.question_keys values (v_q, 'b',
    '{"a":"mf_add_instead","c":"mf_invert_wrong","d":"mf_add_instead"}',
    '3/4 × 2/3 = 6/12 = 1/2.');

  -- 10. application
  insert into public.questions (topic_id, dimension, difficulty, qtype, prompt, options, authored_by)
  values (v_topic, 'application', 3, 'mcq',
    'A garden is 3/5 km long and 1/3 km wide. What is its area?',
    '[{"id":"a","text":"14/15 sq km"},{"id":"b","text":"9/5 sq km"},{"id":"c","text":"4/8 sq km"},{"id":"d","text":"1/5 sq km"}]',
    'claude_draft') returning id into v_q;
  insert into public.question_keys values (v_q, 'd',
    '{"a":"mf_add_instead","b":"mf_invert_wrong","c":"mf_add_instead"}',
    'Area is length × width: 3/5 × 1/3 = 3/15 = 1/5.');

  -- 11. independent execution
  insert into public.questions (topic_id, dimension, difficulty, qtype, prompt, authored_by)
  values (v_topic, 'independent_execution', 2, 'fraction',
    'Work out 2/5 × 3/7. Type your answer as a fraction, for example 3/4.',
    'claude_draft') returning id into v_q;
  insert into public.question_keys values (v_q, '6/35',
    '{"5/12":"mf_add_instead","14/15":"mf_invert_wrong"}',
    '(2 × 3) / (5 × 7) = 6/35.');

  -- 12. independent execution
  insert into public.questions (topic_id, dimension, difficulty, qtype, prompt, authored_by)
  values (v_topic, 'independent_execution', 3, 'fraction',
    'Work out 3/4 × 8/9. Type your answer as a fraction, for example 3/4.',
    'claude_draft') returning id into v_q;
  insert into public.question_keys values (v_q, '2/3',
    '{"11/13":"mf_add_instead","27/32":"mf_invert_wrong"}',
    '(3 × 8) / (4 × 9) = 24/36 = 2/3.');
end $$;
