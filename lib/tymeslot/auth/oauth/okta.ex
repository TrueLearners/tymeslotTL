defmodule Tymeslot.Auth.OAuth.Okta do
  @moduledoc "Validate Okta ID tokens against the configured issuer and bind userinfo to their subject."

  def nonce(challenge),
    do: Base.url_encode64(:crypto.hash(:sha256, "okta-nonce:" <> challenge), padding: false)

  def validate(response, verifier, client_id) do
    with %{"id_token" => token, "access_token" => access} when is_binary(access) <- response,
         {:ok, %{status: 200, body: %{"keys" => keys}}} <-
           Req.get(System.fetch_env!("OKTA_KEYS_URL"), redirect: false),
         {:ok, subject} <-
           verify(token, keys, System.fetch_env!("OKTA_ISSUER"), client_id, verifier) do
      {:ok, {access, subject}}
    else
      _invalid -> {:error, {:invalid_response, :invalid_id_token}}
    end
  end

  @doc false
  def verify(token, keys, expected_issuer, client_id, verifier) do
    challenge = Base.url_encode64(:crypto.hash(:sha256, verifier), padding: false)

    with %{"kid" => kid} when is_binary(kid) <- JOSE.JWT.peek_protected(token).fields,
         %{} = key <- Enum.find(keys, &(&1["kid"] == kid and &1["kty"] == "RSA")),
         {true, jwt, _signature} <-
           JOSE.JWT.verify_strict(JOSE.JWK.from_map(key), ["RS256"], token),
         %{
           "iss" => issuer,
           "aud" => ^client_id,
           "sub" => subject,
           "exp" => exp,
           "iat" => issued,
           "nonce" => value
         } <- jwt.fields,
         now = System.system_time(:second),
         true <- issuer == expected_issuer and value == nonce(challenge),
         true <- is_integer(exp) and exp > now and is_integer(issued) and issued <= now + 60,
         true <- is_binary(subject) and subject != "" do
      {:ok, subject}
    else
      _invalid -> {:error, {:invalid_response, :invalid_id_token}}
    end
  rescue
    _exception -> {:error, {:invalid_response, :invalid_id_token}}
  end
end
