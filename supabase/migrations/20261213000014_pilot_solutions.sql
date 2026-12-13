-- LearnProof Phase 2 · 0014 worked solutions for the pilot questions, and review backfill.
-- Written by Claude as drafts (rubric version 1). Fraction products are not typed in:
-- the calculation engine works them out and they are checked against the approved answer.
-- A teacher should review the wording before the questions are marked approved.

update public.question_keys k set
  solution_steps = $j$[{"title": "Recall the rule", "text": "To multiply fractions, multiply the numerators together and multiply the denominators together."}, {"title": "Check the other options", "text": "Adding the tops and bottoms, flipping a fraction, or finding a common denominator are not part of the multiplication rule."}]$j$::jsonb,
  solution_spec = null,
  mistake_explanations = $j${"a": "Adding the numerators and the denominators is not multiplication. For example, 1/2 × 1/2 is 1/4, not 2/4.", "b": "A common denominator is needed to add or subtract fractions. It is not needed to multiply them.", "c": "Flipping the second fraction is used when dividing. For multiplication, keep both fractions as they are."}$j$::jsonb
from public.questions q
where q.id = k.question_id and q.prompt = $p$To multiply two fractions, you:$p$;

update public.question_keys k set
  solution_steps = $j$[{"title": "Write 1 as a fraction", "text": "1 is the same as 1/1."}, {"title": "Multiply", "text": "(a/b) × (1/1) = (a × 1)/(b × 1) = a/b, which is the fraction you started with."}]$j$::jsonb,
  solution_spec = null,
  mistake_explanations = $j${"a": "Multiplying by 0 gives zero. Multiplying by 1 does not.", "b": "Multiplying by 1 leaves the fraction unchanged. It does not turn it into 1.", "d": "The reciprocal comes from dividing 1 by the fraction, not from multiplying by 1."}$j$::jsonb
from public.questions q
where q.id = k.question_id and q.prompt = $p$Multiplying any fraction by 1 gives:$p$;

update public.question_keys k set
  solution_steps = $j$[{"title": "Read × as \"of\"", "text": "Between fractions, × means \"of\"."}, {"title": "Say it in words", "text": "1/2 × 1/4 means a half of a quarter."}, {"title": "Check the size", "text": "A half of a quarter is one eighth, 1/8."}]$j$::jsonb,
  solution_spec = null,
  mistake_explanations = $j${"b": "\"A half plus a quarter\" is addition, and it makes 3/4. The × sign means \"of\", not \"plus\".", "c": "\"A quarter divided by a half\" is division and gives 1/2, a different answer.", "d": "\"Two quarters\" is 2/4, which is 1/2. That is not a half of a quarter."}$j$::jsonb
from public.questions q
where q.id = k.question_id and q.prompt = $p$What does 1/2 × 1/4 mean?$p$;

update public.question_keys k set
  solution_steps = $j$[{"title": "Count the pieces", "text": "3 columns and 2 rows make 3 × 2 = 6 equal pieces."}, {"title": "Find the shaded part", "text": "One piece out of 6 is 1/6 of the whole."}, {"title": "Match it to a multiplication", "text": "One column is 1/3 of the width, and one row is 1/2 of the height. The piece is 1/2 of 1/3, so 1/3 × 1/2 = 1/6."}]$j$::jsonb,
  solution_spec = null,
  mistake_explanations = $j${"a": "1/3 + 1/2 = 5/6 adds the two fractions. The shaded piece is a small part of the whole, not 5/6 of it.", "c": "2/5 comes from adding the tops and the bottoms. Multiplying the tops and the bottoms gives 1/6.", "d": "1/3 ÷ 1/2 = 2/3 is division. The shaded piece is one out of six, which is much smaller than 2/3."}$j$::jsonb
from public.questions q
where q.id = k.question_id and q.prompt = $p$A rectangle is split into 3 equal columns and 2 equal rows, making 6 equal pieces. One piece is shaded. Which statement shows the shaded part of the whole rectangle?$p$;

update public.question_keys k set
  solution_steps = $j$[{"title": "Understand the problem", "text": "Ravi has 3/4 of a pizza. He eats half of that part."}, {"title": "Choose the method", "text": "\"Half of\" a part means multiply, so we need 1/2 × 3/4."}, {"title": "Check", "text": "1/2 × 3/4 = 3/8, so he ate 3/8 of the whole pizza."}]$j$::jsonb,
  solution_spec = null,
  mistake_explanations = $j${"a": "3/4 − 1/2 takes half of the whole pizza away from his part. \"Half of what he has\" means multiply.", "b": "3/4 + 1/2 would be more than he started with. He ate only part of what he had.", "c": "3/4 ÷ 1/2 asks how many halves fit into 3/4, which is a different question."}$j$::jsonb
from public.questions q
where q.id = k.question_id and q.prompt = $p$Ravi has 3/4 of a pizza. He eats 1/2 of what he has. Which expression gives the part of the whole pizza that he ate?$p$;

update public.question_keys k set
  solution_steps = $j$[{"title": "Recall what \"of\" means", "text": "Between fractions, \"of\" means multiply."}, {"title": "Rewrite", "text": "\"3/4 of 2/3\" is the same as 3/4 × 2/3."}]$j$::jsonb,
  solution_spec = null,
  mistake_explanations = $j${"a": "\"Of\" does not mean add.", "b": "\"Of\" does not mean take away.", "d": "\"Of\" does not mean divide."}$j$::jsonb
from public.questions q
where q.id = k.question_id and q.prompt = $p$In "3/4 of 2/3", the word "of" tells us to:$p$;

update public.question_keys k set
  solution_steps = $j$[{"title": "Compare 2/3 with 1", "text": "2/3 is less than 1."}, {"title": "Use what that means", "text": "Multiplying by a number less than 1 gives less than you started with."}, {"title": "Conclude", "text": "So 3/4 × 2/3 is smaller than 3/4. (Check: 3/4 × 2/3 = 6/12 = 1/2, and 1/2 is less than 3/4.)"}]$j$::jsonb,
  solution_spec = null,
  mistake_explanations = $j${"b": "Multiplying by a number less than 1 makes the result smaller, not bigger.", "c": "The product stays the same only when multiplying by exactly 1.", "d": "You can tell without calculating: 2/3 is less than 1, so the product must be smaller."}$j$::jsonb
from public.questions q
where q.id = k.question_id and q.prompt = $p$3/4 is multiplied by 2/3. Compared with 3/4, the product is:$p$;

update public.question_keys k set
  solution_steps = $j$[{"title": "Decide what makes a product bigger", "text": "5/6 × something is greater than 5/6 only when that something is greater than 1."}, {"title": "Compare each multiplier with 1", "text": "3/4, 1/2 and 2/3 are all less than 1. 3/2 is 1 and a half, which is greater than 1."}, {"title": "Conclude", "text": "So 5/6 × 3/2 is the only product greater than 5/6."}]$j$::jsonb,
  solution_spec = null,
  mistake_explanations = $j${"a": "3/4 is less than 1, so 5/6 × 3/4 is smaller than 5/6.", "b": "1/2 is less than 1, so 5/6 × 1/2 is smaller than 5/6.", "d": "2/3 is less than 1, so 5/6 × 2/3 is smaller than 5/6."}$j$::jsonb
from public.questions q
where q.id = k.question_id and q.prompt = $p$Without calculating, which product is greater than 5/6?$p$;

update public.question_keys k set
  solution_steps = $j$[{"title": "Understand the problem", "text": "The ribbon is 2/3 m long. Meera uses 3/4 of it, so we need 3/4 of 2/3 m."}, {"title": "Choose the method", "text": "\"Of\" means multiply, so work out 3/4 × 2/3."}]$j$::jsonb,
  solution_spec = $j${"kind": "fraction_product", "operands": ["3/4", "2/3"]}$j$::jsonb,
  mistake_explanations = $j${"a": "17/12 m is 2/3 + 3/4. Meera uses a part of the ribbon, so the answer must be less than 2/3 m.", "c": "8/9 m is 2/3 ÷ 3/4. \"Uses 3/4 of it\" means multiply, not divide.", "d": "5/7 m comes from adding the tops (2 + 3) and the bottoms (3 + 4). Multiply them instead."}$j$::jsonb
from public.questions q
where q.id = k.question_id and q.prompt = $p$A ribbon is 2/3 m long. Meera uses 3/4 of it. How many metres of ribbon does she use?$p$;

update public.question_keys k set
  solution_steps = $j$[{"title": "Understand the problem", "text": "The garden is 3/5 km long and 1/3 km wide. The area of a rectangle is length × width."}, {"title": "Choose the method", "text": "Multiply 3/5 × 1/3."}]$j$::jsonb,
  solution_spec = $j${"kind": "fraction_product", "operands": ["3/5", "1/3"]}$j$::jsonb,
  mistake_explanations = $j${"a": "14/15 is 3/5 + 1/3, the two sides added together. Area needs multiplication.", "b": "9/5 is 3/5 ÷ 1/3. Area multiplies the length by the width.", "c": "4/8 comes from adding the tops (3 + 1) and the bottoms (5 + 3). Multiply them instead."}$j$::jsonb
from public.questions q
where q.id = k.question_id and q.prompt = $p$A garden is 3/5 km long and 1/3 km wide. What is its area?$p$;

update public.question_keys k set
  solution_steps = $j$[]$j$::jsonb,
  solution_spec = $j${"kind": "fraction_product", "operands": ["2/5", "3/7"]}$j$::jsonb,
  mistake_explanations = $j${"5/12": "5/12 comes from adding the tops (2 + 3) and the bottoms (5 + 7). To multiply, multiply the tops and multiply the bottoms.", "14/15": "14/15 comes from flipping the second fraction, which is division. For multiplication, keep both fractions as they are.", "default": "Compare each step above with your own working to find where it went different."}$j$::jsonb
from public.questions q
where q.id = k.question_id and q.prompt = $p$Work out 2/5 × 3/7. Type your answer as a fraction, for example 3/4.$p$;

update public.question_keys k set
  solution_steps = $j$[]$j$::jsonb,
  solution_spec = $j${"kind": "fraction_product", "operands": ["3/4", "8/9"]}$j$::jsonb,
  mistake_explanations = $j${"11/13": "11/13 comes from adding the tops (3 + 8) and the bottoms (4 + 9). To multiply, multiply the tops and multiply the bottoms.", "27/32": "27/32 comes from flipping the second fraction, which is division. For multiplication, keep both fractions as they are.", "default": "Compare each step above with your own working to find where it went different."}$j$::jsonb
from public.questions q
where q.id = k.question_id and q.prompt = $p$Work out 3/4 × 8/9. Type your answer as a fraction, for example 3/4.$p$;


-- Every question in the pilot bank must now carry a solution.
do $$
begin
  if exists (select 1 from public.question_keys k join public.questions q on q.id = k.question_id
             where q.authored_by = 'claude_draft' and jsonb_array_length(k.solution_steps) = 0 and k.solution_spec is null) then
    raise exception 'a pilot question has no solution';
  end if;
end $$;

-- Freeze a review for each report that was generated before reviews existed.
insert into public.assessment_reviews (assessment_id, result_id, student_id, topic_id, items, rubric_version, generator, validation_status)
select r.assessment_id, r.id, r.student_id, r.topic_id, public.build_review(r.assessment_id), 1, 'deterministic-v1-backfill',
       case when exists (select 1 from jsonb_array_elements(public.build_review(r.assessment_id)) i where i->>'validation' = 'needs_review')
            then 'needs_review' else 'validated' end
from public.assessment_results r
where not exists (select 1 from public.assessment_reviews v where v.assessment_id = r.assessment_id);
