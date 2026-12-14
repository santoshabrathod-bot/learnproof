-- LearnProof Phase 3 · 0017 follow-up questions for "Multiplying two fractions".
-- Claude drafts, status 'draft', pool 'followup'. A teacher should review them before approval.
-- Answers checked by hand: 4/5 x 1/4 = 1/5   5/6 x 3/10 = 1/4   3/5 x 5/6 = 1/2   4/9 x 3/8 = 1/6
-- Each question carries its worked solution, so reviews never show "needs manual review" for it.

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

  -- F1 recall
  insert into public.questions (topic_id, dimension, difficulty, qtype, prompt, options, authored_by, pool)
  values (v_topic, 'recall', 1, 'mcq', 'When you multiply a/b × c/d, the new denominator is:',
    '[{"id":"a","text":"b + d"},{"id":"b","text":"b × d"},{"id":"c","text":"b ÷ d"},{"id":"d","text":"The larger of b and d"}]',
    'claude_draft', 'followup') returning id into v_q;
  insert into public.question_keys (question_id, correct, wrong_answers, explanation, solution_steps, mistake_explanations) values (v_q, 'b',
    '{"a":"mf_add_instead","c":"mf_invert_wrong","d":"mf_common_denominator"}',
    'Denominators are multiplied together.',
    '[{"title":"Recall the rule","text":"To multiply fractions, multiply the numerators and multiply the denominators."},{"title":"Apply it to the bottom","text":"The new denominator is b × d."}]',
    '{"a":"Adding the denominators is not part of multiplying fractions.","c":"Dividing the denominators belongs to dividing fractions, not multiplying.","d":"Multiplying fractions does not need a common denominator, so no denominator is chosen. They are multiplied."}');

  -- F2 recall
  insert into public.questions (topic_id, dimension, difficulty, qtype, prompt, options, authored_by, pool)
  values (v_topic, 'recall', 2, 'mcq', 'Multiplying a number by 1/2 is the same as:',
    '[{"id":"a","text":"Taking half of it"},{"id":"b","text":"Doubling it"},{"id":"c","text":"Adding 1/2 to it"},{"id":"d","text":"Subtracting 1/2 from it"}]',
    'claude_draft', 'followup') returning id into v_q;
  insert into public.question_keys (question_id, correct, wrong_answers, explanation, solution_steps, mistake_explanations) values (v_q, 'a',
    '{"b":"mf_invert_wrong","c":"mf_add_instead","d":"mf_of_means_subtract"}',
    'Multiplying by 1/2 means taking one half of the amount.',
    '[{"title":"Read × as of","text":"Multiplying by 1/2 means a half of the number."},{"title":"Try a number","text":"1/2 × 8 means a half of 8, which is 4."}]',
    '{"b":"Doubling is dividing by 1/2, not multiplying by it.","c":"Adding 1/2 is a different operation from multiplying by 1/2.","d":"Subtracting 1/2 takes 1/2 away. Multiplying by 1/2 takes half of the amount."}');

  -- F3 concept clarity
  insert into public.questions (topic_id, dimension, difficulty, qtype, prompt, options, authored_by, pool)
  values (v_topic, 'concept_clarity', 1, 'mcq',
    'A strip is cut into 4 equal parts. One part is then cut into 2 equal pieces. What fraction of the whole strip is one small piece?',
    '[{"id":"a","text":"1/8"},{"id":"b","text":"1/6"},{"id":"c","text":"1/2"},{"id":"d","text":"1/4"}]',
    'claude_draft', 'followup') returning id into v_q;
  insert into public.question_keys (question_id, correct, wrong_answers, explanation, solution_steps, mistake_explanations) values (v_q, 'a',
    '{"b":"mf_add_instead","c":"mf_invert_wrong"}',
    'A half of a quarter is an eighth.',
    '[{"title":"Picture the strip","text":"Four equal parts make quarters. Cutting one quarter into 2 equal pieces gives 1/2 of 1/4."},{"title":"Count the whole","text":"If every quarter were cut in 2, the strip would have 4 × 2 = 8 equal pieces, so one small piece is 1/8."}]',
    '{"b":"1/6 comes from adding 4 + 2. The pieces are found by multiplying 4 × 2.","c":"1/2 is the size of the cut, not the size of the small piece in the whole strip.","d":"1/4 is the part that was cut, which is bigger than one of its two pieces."}');

  -- F4 concept clarity
  insert into public.questions (topic_id, dimension, difficulty, qtype, prompt, options, authored_by, pool)
  values (v_topic, 'concept_clarity', 2, 'mcq', 'Why is 1/4 × 1/3 equal to 1/12?',
    '[{"id":"a","text":"A quarter of a third is one piece when the whole is cut into 12 equal parts"},{"id":"b","text":"Because 1/4 and 1/3 are added to make 1/12"},{"id":"c","text":"Because the denominators 4 and 3 are made equal first"},{"id":"d","text":"Because 1/4 is divided by 1/3"}]',
    'claude_draft', 'followup') returning id into v_q;
  insert into public.question_keys (question_id, correct, wrong_answers, explanation, solution_steps, mistake_explanations) values (v_q, 'a',
    '{"b":"mf_add_instead","c":"mf_common_denominator","d":"mf_invert_wrong"}',
    'Cutting each third into 4 equal parts gives 12 equal parts in the whole.',
    '[{"title":"Start with a third","text":"1/3 is one of 3 equal parts of the whole."},{"title":"Take a quarter of it","text":"Cutting that third into 4 equal pieces makes 3 × 4 = 12 equal pieces in the whole."},{"title":"Name one piece","text":"One of those pieces is 1/12 of the whole."}]',
    '{"b":"Adding 1/4 and 1/3 gives 7/12, not 1/12.","c":"A common denominator is for adding or subtracting. It is not needed to multiply.","d":"Dividing 1/4 by 1/3 gives 3/4, which is a different operation."}');

  -- F5 comprehension
  insert into public.questions (topic_id, dimension, difficulty, qtype, prompt, options, authored_by, pool)
  values (v_topic, 'comprehension', 1, 'mcq',
    'A recipe uses 2/3 cup of sugar. Ria makes 1/2 of the recipe. Which expression gives the sugar she needs?',
    '[{"id":"a","text":"2/3 − 1/2"},{"id":"b","text":"2/3 + 1/2"},{"id":"c","text":"2/3 ÷ 1/2"},{"id":"d","text":"1/2 × 2/3"}]',
    'claude_draft', 'followup') returning id into v_q;
  insert into public.question_keys (question_id, correct, wrong_answers, explanation, solution_steps, mistake_explanations) values (v_q, 'd',
    '{"a":"mf_of_means_subtract","b":"mf_add_instead","c":"mf_invert_wrong"}',
    'Half of the recipe means half of 2/3 cup.',
    '[{"title":"Find the amount","text":"The full recipe needs 2/3 cup."},{"title":"Read the problem","text":"Ria makes half of the recipe, so she needs a half of 2/3 cup."},{"title":"Write it","text":"A half of 2/3 is 1/2 × 2/3."}]',
    '{"a":"Subtracting 1/2 would take half a cup away, which is not what making half a recipe means.","b":"Adding 1/2 would give more than the full recipe.","c":"Dividing by 1/2 doubles the amount, which is more than the full recipe."}');

  -- F6 comprehension
  insert into public.questions (topic_id, dimension, difficulty, qtype, prompt, options, authored_by, pool)
  values (v_topic, 'comprehension', 2, 'mcq', 'How do we write "two-fifths of three-sevenths"?',
    '[{"id":"a","text":"2/5 + 3/7"},{"id":"b","text":"2/5 − 3/7"},{"id":"c","text":"2/5 × 3/7"},{"id":"d","text":"2/5 ÷ 3/7"}]',
    'claude_draft', 'followup') returning id into v_q;
  insert into public.question_keys (question_id, correct, wrong_answers, explanation, solution_steps, mistake_explanations) values (v_q, 'c',
    '{"a":"mf_add_instead","b":"mf_of_means_subtract","d":"mf_invert_wrong"}',
    'Between fractions, "of" means multiply.',
    '[{"title":"Spot the word of","text":"\"Two-fifths of three-sevenths\" takes a part of an amount."},{"title":"Write it","text":"A fraction \"of\" an amount is multiplication, so it is 2/5 × 3/7."}]',
    '{"a":"\"Of\" does not mean add.","b":"\"Of\" does not mean take away.","d":"\"Of\" does not mean divide."}');

  -- F7 reasoning
  insert into public.questions (topic_id, dimension, difficulty, qtype, prompt, options, authored_by, pool)
  values (v_topic, 'reasoning', 2, 'mcq', '1/2 is multiplied by 4/5. Compared with 4/5, the product is:',
    '[{"id":"a","text":"Larger, because multiplying makes numbers bigger"},{"id":"b","text":"Smaller, because 1/2 is less than 1"},{"id":"c","text":"Exactly the same"},{"id":"d","text":"Impossible to tell without calculating"}]',
    'claude_draft', 'followup') returning id into v_q;
  insert into public.question_keys (question_id, correct, wrong_answers, explanation, solution_steps, mistake_explanations) values (v_q, 'b',
    '{"a":"mf_multiply_makes_bigger"}',
    'Taking a half of something always gives less than you started with.',
    '[{"title":"Compare 1/2 with 1","text":"1/2 is less than 1."},{"title":"Use what that means","text":"Multiplying by a number less than 1 gives less than you started with."},{"title":"Conclude","text":"So 1/2 × 4/5 is smaller than 4/5. (Check: 1/2 × 4/5 = 4/10 = 2/5, and 2/5 is less than 4/5.)"}]',
    '{"a":"Multiplying by a number less than 1 makes the result smaller, not bigger.","c":"The product stays the same only when multiplying by exactly 1.","d":"You can tell without calculating: 1/2 is less than 1, so the product must be smaller."}');

  -- F8 reasoning
  insert into public.questions (topic_id, dimension, difficulty, qtype, prompt, options, authored_by, pool)
  values (v_topic, 'reasoning', 3, 'mcq', 'Without calculating, which product is the smallest?',
    '[{"id":"a","text":"3/4 × 1/2"},{"id":"b","text":"3/4 × 5/6"},{"id":"c","text":"3/4 × 3/2"},{"id":"d","text":"3/4 × 1"}]',
    'claude_draft', 'followup') returning id into v_q;
  insert into public.question_keys (question_id, correct, wrong_answers, explanation, solution_steps, mistake_explanations) values (v_q, 'a',
    '{"b":"mf_multiply_makes_bigger","c":"mf_multiply_makes_bigger"}',
    'All four multiply 3/4, so the smallest multiplier gives the smallest product.',
    '[{"title":"Compare the multipliers","text":"Each product is 3/4 times a number. The smaller the number, the smaller the product."},{"title":"Order them","text":"1/2 is less than 5/6, which is less than 1, which is less than 3/2."},{"title":"Conclude","text":"So 3/4 × 1/2 is the smallest."}]',
    '{"b":"5/6 is bigger than 1/2, so 3/4 × 5/6 is bigger than 3/4 × 1/2.","c":"3/2 is greater than 1, so this product is even bigger than 3/4.","d":"Multiplying by 1 leaves 3/4 unchanged, which is bigger than 3/4 × 1/2."}');

  -- F9 application
  insert into public.questions (topic_id, dimension, difficulty, qtype, prompt, options, authored_by, pool)
  values (v_topic, 'application', 2, 'mcq',
    'A tank is 4/5 full. Ben uses 1/4 of the water in it. What fraction of the whole tank did he use?',
    '[{"id":"a","text":"21/20"},{"id":"b","text":"1/5"},{"id":"c","text":"16/5"},{"id":"d","text":"11/20"}]',
    'claude_draft', 'followup') returning id into v_q;
  insert into public.question_keys (question_id, correct, wrong_answers, explanation, solution_steps, solution_spec, mistake_explanations) values (v_q, 'b',
    '{"a":"mf_add_instead","c":"mf_invert_wrong","d":"mf_of_means_subtract"}',
    '1/4 of 4/5 is 1/4 × 4/5 = 1/5.',
    '[{"title":"Understand the problem","text":"The tank holds 4/5 of its capacity. Ben uses 1/4 of that water, so we need 1/4 of 4/5."},{"title":"Choose the method","text":"\"Of\" means multiply, so work out 4/5 × 1/4."}]',
    '{"kind":"fraction_product","operands":["4/5","1/4"]}',
    '{"a":"21/20 is 4/5 + 1/4. Ben uses part of the water, so the answer must be less than 4/5.","c":"16/5 is 4/5 ÷ 1/4. \"Uses 1/4 of it\" means multiply, not divide.","d":"11/20 is 4/5 − 1/4. \"A quarter of the water\" means multiply."}');

  -- F10 application
  insert into public.questions (topic_id, dimension, difficulty, qtype, prompt, options, authored_by, pool)
  values (v_topic, 'application', 3, 'mcq',
    'A sheet of paper is 5/6 m long and 3/10 m wide. What is its area?',
    '[{"id":"a","text":"17/15 sq m"},{"id":"b","text":"1/4 sq m"},{"id":"c","text":"25/9 sq m"},{"id":"d","text":"8/16 sq m"}]',
    'claude_draft', 'followup') returning id into v_q;
  insert into public.question_keys (question_id, correct, wrong_answers, explanation, solution_steps, solution_spec, mistake_explanations) values (v_q, 'b',
    '{"a":"mf_add_instead","c":"mf_invert_wrong","d":"mf_add_instead"}',
    'Area is length × width: 5/6 × 3/10 = 15/60 = 1/4.',
    '[{"title":"Understand the problem","text":"The sheet is 5/6 m long and 3/10 m wide. The area of a rectangle is length × width."},{"title":"Choose the method","text":"Multiply 5/6 × 3/10."}]',
    '{"kind":"fraction_product","operands":["5/6","3/10"]}',
    '{"a":"17/15 is 5/6 + 3/10, the two sides added together. Area needs multiplication.","c":"25/9 is 5/6 ÷ 3/10. Area multiplies the length by the width.","d":"8/16 comes from adding the tops (5 + 3) and the bottoms (6 + 10). Multiply them instead."}');

  -- F11 independent execution
  insert into public.questions (topic_id, dimension, difficulty, qtype, prompt, authored_by, pool)
  values (v_topic, 'independent_execution', 2, 'fraction',
    'Work out 3/5 × 5/6. Type your answer as a fraction, for example 3/4.', 'claude_draft', 'followup') returning id into v_q;
  insert into public.question_keys (question_id, correct, wrong_answers, explanation, solution_steps, solution_spec, mistake_explanations) values (v_q, '1/2',
    '{"8/11":"mf_add_instead","18/25":"mf_invert_wrong"}',
    '(3 × 5) / (5 × 6) = 15/30 = 1/2.', '[]',
    '{"kind":"fraction_product","operands":["3/5","5/6"]}',
    '{"8/11":"8/11 comes from adding the tops (3 + 5) and the bottoms (5 + 6). To multiply, multiply the tops and multiply the bottoms.","18/25":"18/25 comes from flipping the second fraction, which is division. For multiplication, keep both fractions as they are.","default":"Compare each step above with your own working to find where it went different."}');

  -- F12 independent execution
  insert into public.questions (topic_id, dimension, difficulty, qtype, prompt, authored_by, pool)
  values (v_topic, 'independent_execution', 3, 'fraction',
    'Work out 4/9 × 3/8. Type your answer as a fraction, for example 3/4.', 'claude_draft', 'followup') returning id into v_q;
  insert into public.question_keys (question_id, correct, wrong_answers, explanation, solution_steps, solution_spec, mistake_explanations) values (v_q, '1/6',
    '{"7/17":"mf_add_instead","32/27":"mf_invert_wrong"}',
    '(4 × 3) / (9 × 8) = 12/72 = 1/6.', '[]',
    '{"kind":"fraction_product","operands":["4/9","3/8"]}',
    '{"7/17":"7/17 comes from adding the tops (4 + 3) and the bottoms (9 + 8). To multiply, multiply the tops and multiply the bottoms.","32/27":"32/27 comes from flipping the second fraction, which is division. For multiplication, keep both fractions as they are.","default":"Compare each step above with your own working to find where it went different."}');
end $$;
