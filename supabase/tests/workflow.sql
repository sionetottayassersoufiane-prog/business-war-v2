
begin;

insert into auth.users(id,email,raw_user_meta_data) values
 ('00000000-0000-4000-8000-000000000001','admin@example.test','{"display_name":"Gestion"}'),
 ('00000000-0000-4000-8000-000000000002','prof@example.test','{"display_name":"Professeur"}'),
 ('00000000-0000-4000-8000-000000000003','a@example.test','{"display_name":"Élève A","role":"admin"}'),
 ('00000000-0000-4000-8000-000000000004','b@example.test','{"display_name":"Élève B"}'),
 ('00000000-0000-4000-8000-000000000005','autre@example.test','{"display_name":"Autre prof"}'),
 ('00000000-0000-4000-8000-000000000006','a2@example.test','{"display_name":"Élève A2"}');
update bw_private.profiles set role = 'admin' where id = '00000000-0000-4000-8000-000000000001';

do $$
declare
  admin constant text := '00000000-0000-4000-8000-000000000001';
  prof constant text := '00000000-0000-4000-8000-000000000002';
  first_student constant text := '00000000-0000-4000-8000-000000000003';
  second_student constant text := '00000000-0000-4000-8000-000000000004';
  second_prof constant text := '00000000-0000-4000-8000-000000000005';
  teammate constant text := '00000000-0000-4000-8000-000000000006';
  r uuid; a uuid; b uuid; invite_a text; invite_b text; d jsonb; snapshot jsonb; a_report jsonb;
begin
  set local role anon;
  begin
    perform public.bw_dashboard('{}');
    raise exception using errcode = 'XX001', message = 'Anonymous can invoke RPC';
  exception when insufficient_privilege then null;
  end;
  set local role authenticated;
  perform set_config('request.jwt.claim.sub',first_student,true);
  perform set_config('request.jwt.claims',jsonb_build_object('sub',first_student)::text,true);
  assert public.bw_dashboard('{}')->'profile'->>'role' = 'student';
  begin
    perform public.bw_create_room('{"title":"Interdit","max_rounds":2,"demand":120,"start_cash":200000}');
    raise exception using errcode = 'XX001', message = 'Student can create room';
  exception when raise_exception then null;
  end;
  begin
    perform * from bw_private.profiles;
    raise exception using errcode = 'XX001', message = 'Private profiles readable';
  exception when insufficient_privilege then null;
  end;

  perform set_config('request.jwt.claim.sub',admin,true);
  perform set_config('request.jwt.claims',jsonb_build_object('sub',admin)::text,true);
  assert public.bw_set_role(jsonb_build_object('account',prof,'role','professor')) = 'professor';
  assert public.bw_set_role(jsonb_build_object('account',second_prof,'role','professor')) = 'professor';
  assert jsonb_array_length(public.bw_accounts('{"query":"prof@example.test"}')) = 1;

  perform set_config('request.jwt.claim.sub',prof,true);
  perform set_config('request.jwt.claims',jsonb_build_object('sub',prof)::text,true);
  r := public.bw_create_room('{"title":"Cas énergie","max_rounds":2,"demand":120,"start_cash":200000}');
  a := public.bw_add_team(jsonb_build_object('room',r,'name','Hélios'));
  b := public.bw_add_team(jsonb_build_object('room',r,'name','Nova'));
  snapshot := public.bw_dashboard(jsonb_build_object('room',r));
  select t->>'code' into invite_a from jsonb_array_elements(snapshot->'room'->'teams') t where t->>'id'=a::text;
  select t->>'code' into invite_b from jsonb_array_elements(snapshot->'room'->'teams') t where t->>'id'=b::text;
  assert length(invite_a) = 32;
  assert length(invite_b) = 32;

  perform set_config('request.jwt.claim.sub',second_prof,true);
  perform set_config('request.jwt.claims',jsonb_build_object('sub',second_prof)::text,true);
  assert public.bw_dashboard(jsonb_build_object('room',r))->'room' = 'null'::jsonb;
  assert (select count(*) from public.bw_events where room_id = r) = 0;
  begin
    perform public.bw_resolve(jsonb_build_object('room',r,'round',1));
    raise exception using errcode = 'XX001', message = 'Unrelated professor can resolve';
  exception when raise_exception then null;
  end;

  perform set_config('request.jwt.claim.sub',first_student,true);
  perform set_config('request.jwt.claims',jsonb_build_object('sub',first_student)::text,true);
  assert public.bw_join(jsonb_build_object('code',invite_a)) = r;
  assert public.bw_join(jsonb_build_object('code',invite_a)) = r;
  snapshot := public.bw_dashboard(jsonb_build_object('room',r));
  assert (select not (t ? 'code') from jsonb_array_elements(snapshot->'room'->'teams') t where t->>'id'=b::text);
  d := jsonb_build_object('room',r,'round',1,'version',0,'price',1600,'production',40,
    'marketing',6000,'quality',4000,'loan',20000);
  assert public.bw_decision(d) = 1;
  begin
    perform public.bw_decision(d);
    raise exception using errcode = 'XX001', message = 'Stale decision can overwrite';
  exception when raise_exception then null;
  end;
  begin
    perform public.bw_decision(d || '{"version":1,"price":99999}');
    raise exception using errcode = 'XX001', message = 'Invalid price accepted';
  exception when raise_exception then null;
  end;
  perform public.bw_message(jsonb_build_object('room',r,'team',a,'body','Message interne'));
  perform public.bw_message(jsonb_build_object('room',r,'body','Message de classe'));
  begin
    perform public.bw_message(jsonb_build_object('room',r,'team',b,'body','Accès interdit'));
    raise exception using errcode = 'XX001', message = 'Cross-team message accepted';
  exception when raise_exception then null;
  end;

  perform set_config('request.jwt.claim.sub',teammate,true);
  perform set_config('request.jwt.claims',jsonb_build_object('sub',teammate)::text,true);
  assert public.bw_join(jsonb_build_object('code',invite_a)) = r;
  assert (public.bw_dashboard(jsonb_build_object('room',r))->'room'->'decision'->>'price')::int = 1600;
  assert public.bw_decision(d || '{"version":1}') = 2;

  perform set_config('request.jwt.claim.sub',second_student,true);
  perform set_config('request.jwt.claims',jsonb_build_object('sub',second_student)::text,true);
  assert public.bw_join(jsonb_build_object('code',invite_b)) = r;
  snapshot := public.bw_dashboard(jsonb_build_object('room',r));
  assert snapshot->'room'->'decision' = 'null'::jsonb;
  assert jsonb_array_length(snapshot->'room'->'messages') = 1;
  assert (select count(*) from public.bw_events where team_id = a) = 0;
  begin
    insert into public.bw_events(room_id) values (r);
    raise exception using errcode = 'XX001', message = 'Client can write event';
  exception when insufficient_privilege then null;
  end;

  perform set_config('request.jwt.claim.sub',prof,true);
  perform set_config('request.jwt.claims',jsonb_build_object('sub',prof)::text,true);
  assert public.bw_resolve(jsonb_build_object('room',r,'round',1)) = 1;
  snapshot := public.bw_dashboard(jsonb_build_object('room',r));
  assert (snapshot->'room'->>'round')::integer = 2;
  select t into a_report from jsonb_array_elements(snapshot->'room'->'history') t where t->>'team_id'=a::text;
  assert a_report @> '{"cash":230200,"debt":16000,"equity":214200,"profit":14200,"sold":40}';
  begin
    perform public.bw_resolve(jsonb_build_object('room',r,'round',1));
    raise exception using errcode = 'XX001', message = 'Round closed twice';
  exception when raise_exception then null;
  end;
  assert public.bw_resolve(jsonb_build_object('room',r,'round',2)) = 2;
  assert (public.bw_dashboard(jsonb_build_object('room',r))->'room'->>'finished')::boolean;
end;
$$;

rollback;
