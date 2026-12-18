-- Feedback is rated with 1 to 5 stars (2026-12-18), no longer three words.
alter table public.feedback drop constraint feedback_rating_check;
alter table public.feedback add constraint feedback_rating_check check (rating between 1 and 5);
