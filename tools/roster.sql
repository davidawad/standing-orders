-- Judges of formbook's courts from CourtListener's people-db bulk CSVs and FJC's CSVs (in .cache/roster/).
-- One JSON line per (court, person): {"court_id", "entry"}; entry keys are CourtListener column names (docs/SCHEMA.md).
-- A judge: an open position (no date_termination) of a judicial position_type at a formbook court.
-- Dropped (written to .cache/roster/excluded.jsonl): deceased per CourtListener date_dod or FJC Death Year, or an
-- FJC-linked person (fjc_id = FJC jid) with no open FJC commission. is_alias_of_id rows count as their person.
create table courts as select unnest(map_keys(courts::MAP(VARCHAR, JSON))) as id from read_json('data/courts.json', columns={courts: 'JSON'});
create table pos as select * from read_csv('.cache/roster/people-db-positions.csv', header=true, all_varchar=true, escape='\', quote='"');
create table ppl as select * from read_csv('.cache/roster/people-db-people.csv', header=true, all_varchar=true, escape='\', quote='"');
create table fjs as select * from read_csv('.cache/roster/fjc-federal-judicial-service.csv', header=true, all_varchar=true);
create table fjj as select * from read_csv('.cache/roster/fjc-judges.csv', header=true, all_varchar=true);
create table fjc as
  select j.jid, max(case when j."Death Year" is not null and trim(j."Death Year") <> '' then 1 else 0 end) as dead,
    max(case when s."Termination Date" is null then 1 else 0 end) as open,
    max(case when s."Termination Date" is null and s."Senior Status Date" is not null then 1 else 0 end) as senior
  from fjj j left join fjs s on s.nid = j.nid group by j.jid;
create table open_pos as
  select coalesce(nullif(p0.is_alias_of_id, ''), pos.person_id) as person_id, pos.*  exclude (person_id)
  from pos join courts c on c.id = pos.court_id left join ppl p0 on p0.id = pos.person_id
  where pos.date_termination is null and coalesce(pos.position_type, '') not in ('', 'clerk', 'prac', 'da');
create table seat as
  select o.court_id, o.person_id, p.slug, p.name_first, p.name_middle, p.name_last, p.name_suffix, p.fjc_id, p.date_dod,
    f.dead, f.open, f.senior,
    list({'id': try_cast(o.id as bigint), 'position_type': o.position_type, 'job_title': coalesce(o.job_title, ''),
      'date_start': o.date_start, 'how_selected': o.how_selected, 'location_city': o.location_city,
      'location_state': o.location_state} order by o.date_start) as positions
  from open_pos o join ppl p on p.id = o.person_id left join fjc f on f.jid = p.fjc_id and coalesce(p.fjc_id, '') <> ''
  group by all;
copy (select court_id, person_id, trim(concat_ws(' ', name_first, name_middle, name_last)) as name,
    case when date_dod is not null then 'deceased (CourtListener date_dod)' when dead = 1 then 'deceased (FJC death year)'
      else 'no open FJC commission' end as reason
  from seat where date_dod is not null or dead = 1 or open = 0) to '.cache/roster/excluded.jsonl' (format json);
copy (select court_id, {
    'id': person_id || '-' || coalesce(nullif(slug, ''), lower(name_last)),
    'person_id': try_cast(person_id as bigint), 'slug': coalesce(slug, ''),
    'name_first': coalesce(name_first, ''), 'name_middle': coalesce(name_middle, ''), 'name_last': coalesce(name_last, ''),
    'name_suffix': coalesce(name_suffix, ''), 'fjc_id': nullif(fjc_id, ''), 'positions': positions,
    'service': case when senior = 1 then 'senior' when open = 1 then 'active' else 'unknown' end} as entry
  from seat where date_dod is null and coalesce(dead, 0) = 0 and coalesce(open, 1) = 1
  order by court_id, person_id) to '.cache/roster/generated.jsonl' (format json);
