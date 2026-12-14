-- Cognitive framework Phase 1 tests.
\set ON_ERROR_STOP 1
create schema if not exists t;

select t.ok((select count(*) = 6 from public.cognitive_parameters), 'six parameters');
select t.ok((select string_agg(code, ',' order by sort_order) = 'P1,P2,P3,P4,P5,P6' from public.cognitive_parameters), 'P1-P6 in canonical order');
select t.ok((select legacy_key::text from public.cognitive_parameters where code = 'P3') = 'reasoning'
        and (select legacy_key::text from public.cognitive_parameters where code = 'P5') = 'comprehension'
        and (select legacy_key::text from public.cognitive_parameters where code = 'P6') = 'independent_execution', 'legacy keys map to canonical codes');
select t.ok(public.grade_band_weights_valid(1), 'seed weights total 100 in every band');
select t.ok(not public.grade_band_weights_valid(2), 'unknown version is not valid');
select t.ok((select sum(weight) from public.grade_band_weightages where version = 1 and band_code = '8-10') = 100, '8-10 sums to 100');
select t.ok((select sum(weight) + 10 from public.grade_band_weightages where version = 1 and band_code = '5-7') = 100, '5-7 sums to 100 with combined 10');
select t.ok((select count(*) = 2 from public.grade_band_weightages where version = 1 and band_code = '5-7' and combined_group is not null), '5-7 P4 and P6 share one combined weight');
select t.ok(public.band_for_class(5) = '5-7' and public.band_for_class(7) = '5-7' and public.band_for_class(8) = '8-10'
        and public.band_for_class(10) = '8-10' and public.band_for_class(11) = '11-12' and public.band_for_class(12) = '11-12'
        and public.band_for_class(4) is null, 'class to band mapping');
select t.ok((select jsonb_array_length(value) = 4 from public.app_config_current where key = 'scoring.mastery_bands'), 'four mastery bands');
select t.ok((select value #>> '{foundation,weights,P2}' = '0.55' from public.app_config_current where key = 'scoring.composite_indices'), 'index weights stored');
select t.ok((select ((value #>> '{}')::numeric) = 2.5 from public.app_config_current where key = 'scoring.evidence_min_marks'), 'evidence threshold 2.5 marks');

-- Foundation + competency weights each total 1.0.
select t.ok((select (select sum(v::numeric) from jsonb_each_text(value #> '{foundation,weights}') e(k, v)) = 1
                and (select sum(v::numeric) from jsonb_each_text(value #> '{competency,weights}') e(k, v)) = 1
             from public.app_config_current where key = 'scoring.composite_indices'), 'index coefficients total 1');

-- Append-only and read-only for users.
do $$ begin
  begin update public.grade_band_weightages set weight = 1 where version = 1; raise exception 'update allowed'; exception when others then if sqlerrm = 'update allowed' then raise; end if; end;
  begin delete from public.cognitive_parameters; raise exception 'delete allowed'; exception when others then if sqlerrm = 'delete allowed' then raise; end if; end;
end $$;
select t.ok(true, 'weights and parameters are immutable');

-- Existing results carry the prototype label.
select t.ok(not exists (select 1 from public.assessment_results where scoring_version is null), 'results have a scoring version');
