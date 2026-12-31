"""/me — the authenticated account."""

from __future__ import annotations

from fastapi import APIRouter, Response, status

from ava_api.deps import DB, CurrentUser, SettingsDep, StorageDep
from ava_api.errors import responses
from ava_api.schemas.auth import UpdateUserRequest, User
from ava_api.services.auth import delete_account, update_user
from ava_api.web_cookies import clear_auth_cookies

router = APIRouter(prefix="/me", tags=["me"], responses=responses(401, 403))


@router.get("", response_model=User, summary="Current user")
async def get_me(user: CurrentUser) -> User:
    return User.model_validate(user)


@router.patch("", response_model=User, summary="Update profile", responses=responses(422))
async def patch_me(body: UpdateUserRequest, user: CurrentUser, db: DB) -> User:
    return User.model_validate(await update_user(db, user, body))


@router.delete(
    "",
    status_code=status.HTTP_204_NO_CONTENT,
    summary="Delete the account and all owned data and files",
)
async def delete_me(
    user: CurrentUser, db: DB, storage: StorageDep, settings: SettingsDep
) -> Response:
    await delete_account(db, storage, user)
    response = Response(status_code=status.HTTP_204_NO_CONTENT)
    clear_auth_cookies(response, settings)
    return response
