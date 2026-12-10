import { Link } from 'react-router-dom';
export function Brand() {
  return <Link to="/" className="inline-flex items-center gap-3 font-extrabold text-ink no-underline text-2xl" aria-label="BIDU — início">
    <svg aria-hidden="true" width="40" height="40" viewBox="0 0 40 40"><rect width="40" height="40" rx="12" fill="#F08A2E"/><g fill="#1A100A"><ellipse cx="12" cy="13" rx="3.5" ry="5"/><ellipse cx="20" cy="9" rx="3.5" ry="5"/><ellipse cx="28" cy="13" rx="3.5" ry="5"/><path d="M9 27c0-5 7-10 11-10s11 5 11 10c0 7-7 4-11 4s-11 3-11-4Z"/></g></svg>
    BIDU
  </Link>;
}
