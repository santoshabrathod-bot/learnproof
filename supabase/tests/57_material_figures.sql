-- Captured figures: owner-only write, centre-only read, caps, reset.
\set ON_ERROR_STOP 1
insert into auth.users (email, raw_user_meta_data) values
  ('mf_own@test', '{"role":"educator","full_name":"MF Owner"}'),
  ('mf_own2@test', '{"role":"educator","full_name":"MF Other"}');
select id as own from auth.users where email = 'mf_own@test' \gset
select id as own2 from auth.users where email = 'mf_own2@test' \gset
set role authenticated;
select set_config('request.jwt.claim.sub', :'own', false);
select create_institution('MF Centre', 'Pune') as inst \gset
select set_config('request.jwt.claim.sub', :'own2', false);
select create_institution('MF Other Centre', 'Pune') as inst2 \gset
select set_config('request.jwt.claim.sub', :'own', false);
select material_add(:'inst', 7, null, 'Figures chapter', 'x') as m1 \gset
select attachment_register('material', :'m1', 'book.pdf', 'application/pdf', 5000)->>'id' as f1 \gset
select material_figure_add(:'f1', 3, 'Fig. 12.4', 'Two triangles placed one over the other', '<svg viewBox="0 0 10 10"><polygon points="1,1 9,1 5,9" fill="none" stroke="black"/></svg>') as fig1 \gset
select t.ok(jsonb_array_length(material_figures_for(array[:'m1'::uuid])) = 1, 'the owner sees the figure');
select t.fails(format($$select material_figure_add(%L, 1, 'x', 'too short', 'not svg')$$, :'f1'), 'a figure that is not an svg is refused');
select set_config('request.jwt.claim.sub', :'own2', false);
select t.ok(jsonb_array_length(material_figures_for(array[:'m1'::uuid])) = 0, 'another centre sees nothing');
select t.fails(format($$select material_figure_add(%L, 1, 'x', 'a caption here', '<svg viewBox="0 0 10 10"><circle cx="5" cy="5" r="3"/></svg>')$$, :'f1'), 'another centre cannot add');
select t.fails(format($$select material_figure_remove(%L)$$, :'fig1'), 'another centre cannot remove');
select set_config('request.jwt.claim.sub', :'own', false);
select material_figures_reset(:'f1');
select t.ok(jsonb_array_length(material_figures_for(array[:'m1'::uuid])) = 0, 'reset clears the file''s figures');
select material_figure_add(:'f1', 3, 'Fig. 12.4', 'Two triangles placed one over the other', '<svg viewBox="0 0 10 10"><polygon points="1,1 9,1 5,9" fill="none" stroke="black"/></svg>') as fig2 \gset
select material_figure_remove(:'fig2');
select t.ok(jsonb_array_length(material_figures_for(array[:'m1'::uuid])) = 0, 'the owner can remove one');
select t.fails($$select * from public.material_figures$$, 'direct table reads are closed');
reset role;
