defmodule Tymeslot.Media.R2 do
  @moduledoc """
  Write through to the private R2 bucket before acknowledging an upload.
  The Render entrypoint rebuilds the local working copy on every boot.
  """

  alias Tymeslot.Media.Uploads

  def persist(path), do: run(:put, path)
  def delete(path), do: run(:delete, path)

  def remove_directory(path) do
    case run(:directory, path) do
      :ok -> File.rm_rf(path)
      {:error, reason} -> {:error, reason, path}
    end
  end

  defp run(operation, path) do
    case System.get_env("R2_BUCKET") do
      nil -> :ok
      bucket -> transfer(operation, path, bucket)
    end
  end

  defp transfer(operation, path, bucket) do
    with {:ok, absolute} <- Uploads.resolve(path),
         root = Path.expand(Uploads.root()),
         true <- absolute != root do
      remote = "r2:" <> bucket <> "/" <> Path.relative_to(absolute, root)

      args =
        case operation do
          :put -> ["copyto", "--ignore-times", absolute, remote]
          :delete -> ["deletefile", remote]
          :directory -> ["purge", remote]
        end

      case System.cmd("rclone", args, stderr_to_stdout: true) do
        {_output, 0} -> :ok
        {_output, status} when operation != :put and status in [3, 4] -> :ok
        {_output, _status} -> {:error, :r2_transfer_failed}
      end
    else
      _invalid -> {:error, :invalid_path}
    end
  end
end
