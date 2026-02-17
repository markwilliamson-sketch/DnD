module ApplicationHelper
  def format_bytes(bytes)
    number_to_human_size(bytes.to_i, precision: 2)
  end

  def format_duration(seconds)
    return "-" if seconds.blank?

    "#{seconds.round(2)}s"
  end
end
