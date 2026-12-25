
export type ObservationStatus =
  | "not_started"
  | "draft"
  | "submitted"
  | "acknowledged";

export const OBSERVATION_STATUSES: ObservationStatus[] = [
  "not_started",
  "draft",
  "submitted",
  "acknowledged",
];

export function toObservationStatus(status: string | null): ObservationStatus {
  switch (status) {
    case "draft":
    case "submitted":
    case "acknowledged":
      return status;
    default:
      return "not_started";
  }
}

/** An observation counts as done once the observer has submitted it. */
export function isCompleted(status: ObservationStatus): boolean {
  return status === "submitted" || status === "acknowledged";
}
