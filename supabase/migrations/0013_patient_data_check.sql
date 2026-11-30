-- Patient data check. The Selects have not all been cleaned up yet, so some
-- shots may still show a patient's face, name, wristband, paperwork or a
-- screen with their details. Before every render the marketer must say either
-- that they've checked every shot and there's nothing, or that there may be
-- patient data, with where. A flag goes to Made Clear (on /fine-edits) to
-- clean up in post, and shows as an alert on the approval page, where a
-- flagged version can only be approved with an explicit acknowledgement.
--
-- clip_versions.patient_data:
--   {"check": "clear" | "flagged",
--    "note": where and what, needed when flagged,
--    "auto": [{"stretch": n, "tc": "0:12", "text": shot description,
--              "patient": bool, "screenData": bool}]   -- the tagger's own flags on the kept shots
--   }
-- Versions made before this migration have null (shown as "not checked").

alter table public.clip_versions add column if not exists patient_data jsonb;
comment on column public.clip_versions.patient_data is
  'Marketer''s patient data check before render: clear, or flagged with a note for Made Clear to clean up.';

alter table public.clip_versions drop constraint if exists patient_data_shape;
alter table public.clip_versions add constraint patient_data_shape check (
  patient_data is null
  or (patient_data->>'check' = 'clear')
  or (patient_data->>'check' = 'flagged' and length(trim(coalesce(patient_data->>'note', ''))) > 0)
);

-- New versions must carry the check.
alter policy "marketers queue versions" on public.clip_versions
  with check ((select public.my_role()) in ('marketer', 'admin') and created_by = (select auth.uid())
    and status = 'queued' and storage_path is null and sha256 is null and preview_path is null
    and patient_data is not null);

-- Approving a flagged version needs the reviewer to tick that they've seen the alert.
alter table public.reviews add column if not exists patient_data_ack boolean not null default false;
comment on column public.reviews.patient_data_ack is
  'Reviewer confirmed they saw the patient data alert and the file is clean (or has been cleaned up).';

-- Made Clear marks a flag as dealt with (admin only, these columns only).
alter table public.clip_versions add column if not exists patient_data_done_at timestamptz;
alter table public.clip_versions add column if not exists patient_data_done_note text check (char_length(patient_data_done_note) <= 1000);
revoke update on public.clip_versions from anon, authenticated;
grant update (patient_data_done_at, patient_data_done_note) on public.clip_versions to authenticated;
drop policy if exists "made clear closes patient data flags" on public.clip_versions;
create policy "made clear closes patient data flags" on public.clip_versions for update to authenticated
  using ((select public.my_role()) = 'admin')
  with check ((select public.my_role()) = 'admin');

create or replace function public.apply_review() returns trigger
language plpgsql security definer set search_path = '' as $$
declare v public.clip_versions;
begin
  select * into v from public.clip_versions where id = new.version_id for update;
  if v.status <> 'awaiting_review' then
    raise exception 'This version is %; only versions awaiting review can be reviewed', v.status;
  end if;
  if new.decision = 'approved' and v.patient_data->>'check' = 'flagged' and not coalesce(new.patient_data_ack, false) then
    raise exception 'This version was flagged for patient data. Confirm you have checked it before approving.';
  end if;
  new.sha256 := v.sha256;
  update public.clip_versions set status = new.decision where id = new.version_id;
  return new;
end $$;
revoke execute on function public.apply_review() from public, anon, authenticated;
