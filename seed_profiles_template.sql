-- Run only after creating the five users in Supabase Authentication.
-- Replace each UUID with the user's actual Authentication > Users ID.
-- Run this as project owner in SQL Editor.
insert into public.profiles (id, full_name, role, sales_code) values
('00000000-0000-0000-0000-000000000001','AmConnect Admin','admin',null),
('00000000-0000-0000-0000-000000000002','Telecaller 1','telecaller',null),
('00000000-0000-0000-0000-000000000003','Telecaller 2','telecaller',null),
('00000000-0000-0000-0000-000000000004','Sales 2','sales','sales2'),
('00000000-0000-0000-0000-000000000005','Sales 3','sales','sales3')
on conflict (id) do update set full_name=excluded.full_name, role=excluded.role, sales_code=excluded.sales_code;
