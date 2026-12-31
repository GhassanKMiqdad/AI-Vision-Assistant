/**
 * Compile-time proof that the hand-written API types (types.ts) match the contract
 * generated from packages/shared-contracts/openapi.json (schema.gen.ts).
 *
 * Nothing here runs: `pnpm typecheck` fails if any assertion below is not `true`,
 * i.e. the moment a field is added, removed, renamed or changes type on either side.
 *
 * Two comparisons:
 *  - Responses: `Wire<Generated>`. Pydantic always serialises every field, including
 *    those that merely have a default (which OpenAPI marks optional), so on the wire every
 *    property is present. `Wire` removes optionality (deeply) but keeps `| null`.
 *  - Requests: compared as generated (`defaultNonNullable: false`, see scripts/gen-api.mjs),
 *    so a field the server defaults (e.g. `allow_write`) stays optional for the client.
 *
 * Equality is mutual assignability, checked deeply by TypeScript.
 */
import type { components, operations } from "./schema.gen";
import type * as T from "./types";

type S = components["schemas"];

/** What actually arrives in a response body: every property present. */
export type Wire<X> = X extends readonly (infer U)[]
  ? Wire<U>[]
  : X extends object
    ? { [K in keyof X]-?: Wire<Exclude<X[K], undefined>> }
    : X;

type Mutual<A, B> = [A] extends [B] ? ([B] extends [A] ? true : false) : false;
type Assert<V extends true> = V;

/** Hand-written response type ≡ generated schema as it appears on the wire. */
type Res<H, G> = Mutual<H, Wire<G>>;
/** Hand-written request type ≡ generated schema. */
type Req<H, G> = Mutual<H, G>;

/** Each entry must be `true`; tsc reports the failing line. No runtime value. */
export type ContractChecks = [
  // auth
  Assert<Req<T.RegisterRequest, S["RegisterRequest"]>>,
  Assert<Req<T.LoginRequest, S["LoginRequest"]>>,
  Assert<Req<T.RefreshRequest, S["RefreshRequest"]>>,
  Assert<Req<T.UpdateUserRequest, S["UpdateUserRequest"]>>,
  Assert<Res<T.User, S["User"]>>,
  Assert<Res<T.AuthResponse, S["AuthResponse"]>>,
  // account recovery (v1.2)
  Assert<Req<T.PasswordResetRequest, S["PasswordResetRequest"]>>,
  Assert<Req<T.PasswordResetConfirm, S["PasswordResetConfirm"]>>,
  Assert<Req<T.EmailVerifyConfirm, S["EmailVerifyConfirm"]>>,
  Assert<Res<T.RecoveryAccepted, S["RecoveryAccepted"]>>,
  Assert<Res<T.AccountCapabilities, S["AccountCapabilities"]>>,
  // system
  Assert<Res<T.Health, S["Health"]>>,
  Assert<Res<T.ProviderStatus, S["ProviderStatus"]>>,
  Assert<Res<T.CapabilityLimits, S["Limits"]>>,
  Assert<Res<T.Capabilities, S["Capabilities"]>>,
  // sessions
  Assert<Req<T.UpdateSessionRequest, S["UpdateSessionRequest"]>>,
  Assert<Res<T.SessionSummary, S["SessionSummary"]>>,
  Assert<Res<T.Page<T.SessionSummary>, S["SessionPage"]>>,
  Assert<Res<T.ImageAsset, S["ImageAsset"]>>,
  Assert<Res<T.SessionDetail, S["SessionDetail"]>>,
  Assert<Req<T.CreateAnalysisRequest, S["CreateAnalysisRequest"]>>,
  Assert<Res<T.ProviderRef, S["ProviderRef"]>>,
  Assert<Res<T.Analysis, S["Analysis"]>>,
  Assert<Res<T.AnalysisResult, S["AnalysisResult"]>>,
  Assert<Res<T.Box, S["Box"]>>,
  Assert<Res<T.DetectedObject, S["DetectedObject"]>>,
  Assert<Res<T.TextBlock, S["TextBlock"]>>,
  Assert<Res<T.DocumentField, S["DocumentField"]>>,
  Assert<Res<T.DocumentStructure, S["DocumentStructure"]>>,
  Assert<Res<T.DominantColor, S["DominantColor"]>>,
  Assert<Res<T.ImageMeasurements, S["ImageMeasurements"]>>,
  Assert<Res<T.QualityReport, S["QualityReport"]>>,
  Assert<Req<T.CreateMessageRequest, S["CreateMessageRequest"]>>,
  Assert<Res<T.Message, S["Message"]>>,
  Assert<Res<T.MessageExchange, S["MessageExchange"]>>,
  Assert<
    Mutual<
      T.ImageVariant,
      NonNullable<NonNullable<operations["get_image_api_v1_sessions__session_id__image_get"]["parameters"]["query"]>["variant"]>
    >
  >,
  Assert<
    Mutual<
      T.PageImageVariant,
      NonNullable<
        NonNullable<
          operations["get_page_image_api_v1_sessions__session_id__pages__page__image_get"]["parameters"]["query"]
        >["variant"]
      >
    >
  >,
  // errors
  Assert<Res<T.ErrorBody, S["ErrorBody"]>>,
  Assert<Res<T.ErrorResponse, S["ErrorResponse"]>>,
  Assert<Mutual<T.ErrorCode, S["ErrorBody"]["code"]>>,
  // agent (v1.1)
  Assert<Req<T.CreateAgentRunRequest, S["CreateAgentRunRequest"]>>,
  Assert<Res<T.AgentRun, S["AgentRun"]>>,
  Assert<Res<T.AgentStep, S["AgentStep"]>>,
  Assert<Res<T.AgentRunDetail, S["AgentRunDetail"]>>,
  Assert<Mutual<T.AgentRunStatus, S["AgentRun"]["status"]>>,
];
