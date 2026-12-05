-- A staff review can also be of a trend from the pilot records, which have no simulated dataset: dataset_id may be empty.
-- Empty means "the pilot records". The table stays append only and audited.

alter table public.prediction_reviews alter column dataset_id drop not null;
comment on column public.prediction_reviews.dataset_id is 'The simulated dataset of the trend. Empty: the trend came from the pilot records.';
drop index public.prediction_reviews_trend_idx;
create index prediction_reviews_trend_idx on public.prediction_reviews (dataset_id nulls first, category, reviewed_at desc);

notify pgrst, 'reload schema';
