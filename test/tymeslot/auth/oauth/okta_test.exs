defmodule Tymeslot.Auth.OAuth.OktaTest do
  use ExUnit.Case, async: true

  alias Tymeslot.Auth.OAuth.Okta

  setup_all do
    key = JOSE.JWK.generate_key({:rsa, 2048})
    {_metadata, public} = JOSE.JWK.to_public_map(key)
    %{key: key, keys: [Map.put(public, "kid", "fixture")]}
  end

  test "binds the signed identity to the issuer, client and PKCE transaction", ctx do
    claims = %{
      "sub" => "organizer",
      "iss" => "https://example.okta.com",
      "aud" => "scheduler",
      "iat" => System.system_time(:second),
      "exp" => System.system_time(:second) + 120,
      "nonce" => Okta.nonce(Base.url_encode64(:crypto.hash(:sha256, "verifier"), padding: false))
    }

    verify = fn changes ->
      {_header, jwt} =
        ctx.key
        |> JOSE.JWT.sign(%{"alg" => "RS256", "kid" => "fixture"}, Map.merge(claims, changes))
        |> JOSE.JWS.compact()

      Okta.verify(jwt, ctx.keys, claims["iss"], claims["aud"], "verifier")
    end

    assert verify.(%{}) == {:ok, "organizer"}

    for change <- [%{"iss" => "other"}, %{"aud" => "other"}, %{"exp" => 0}, %{"nonce" => "other"}] do
      assert {:error, _} = verify.(change)
    end

    assert {:error, _} = Okta.verify("malformed", [], claims["iss"], claims["aud"], "verifier")
  end
end
