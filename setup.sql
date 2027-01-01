-- Demo only: anyone with the site link can read and change this data.
create table docs (kind text, id text, data jsonb not null, primary key (kind, id));
alter table docs enable row level security;
create policy demo_all on docs for all to anon using (true) with check (true);
grant select, insert, update, delete on docs to anon;
