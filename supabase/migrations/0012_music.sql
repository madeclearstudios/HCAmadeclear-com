-- Music from the cleared HCA track library (site/music/tracks.json, pipeline 32).
-- music: {"track": id, "title", "artist", "start": seconds into the track,
--         "level": dB for the music, "source": "keep" | "duck" | "mute"}
-- null = no music: the sound recorded with the footage, as shot.
-- Every rendered version keeps this, so clip_versions doubles as the usage
-- log shown on /music-usage.html.
alter table public.clip_versions add column if not exists music jsonb;
comment on column public.clip_versions.music is 'Music track from the cleared library and how it was mixed; null = no music.';
