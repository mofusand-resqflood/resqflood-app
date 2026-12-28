-- RQF-423: 3 sample deliveries for Dewan MBPJ, for testing only.
-- TEST-POD-1 shows first on the Deliver tab, then 2, then 3.
insert into public.convoys
  (organisation_id, shelter_id, code, status, created_by, created_at)
select s.organisation_id, s.id, 'TEST-POD-' || i, 'en_route', m.id,
       now() + make_interval(secs => 10 - i)
from public.shelters s
join public.shelter_managers m on m.shelter_id = s.id
cross join generate_series(1, 3) as i
where s.id = '5e1e0000-0000-4000-8000-000000000003'
on conflict do nothing;

insert into public.convoy_cargo (convoy_id, item_name, unit, expected_quantity)
select c.id, 'Test water', 'bottles', 10
from public.convoys c
where c.code like 'TEST-POD-%'
  and not exists (select 1 from public.convoy_cargo g where g.convoy_id = c.id);

insert into public.aid_pledges
  (organisation_id, shelter_id, item_name, quantity, unit, status, created_by)
select c.organisation_id, c.shelter_id, c.code || ' water', 10, 'bottles',
       'in_transit', c.created_by
from public.convoys c
where c.code like 'TEST-POD-%'
  and not exists (
    select 1 from public.aid_pledges p where p.item_name = c.code || ' water');

-- After testing, remove the "--" below and run only these lines.
-- delete from public.deliveries where convoy_id in (select id from public.convoys where code like 'TEST-POD-%');
-- delete from public.proof_of_delivery where convoy_id in (select id from public.convoys where code like 'TEST-POD-%');
-- delete from public.convoy_steps where convoy_id in (select id from public.convoys where code like 'TEST-POD-%');
-- delete from public.convoy_unloading_checklists where convoy_id in (select id from public.convoys where code like 'TEST-POD-%');
-- delete from public.convoy_cargo where convoy_id in (select id from public.convoys where code like 'TEST-POD-%');
-- delete from public.convoys where code like 'TEST-POD-%';
-- delete from public.aid_pledges where item_name like 'TEST-POD-%';
