# frozen_string_literal: true

class ApiController < ActionController::API
  before_action do
    info = ApplicationRecord.connection.select_one(<<~SQL)
      SELECT inet_server_addr()::text AS server,
             pg_is_in_recovery() AS is_replica
    SQL

    Rails.logger.info(
      "DB ROUTING method=#{request.request_method} " \
      "role=#{ApplicationRecord.current_role} target=#{info.inspect}"
    )
  end

  def authorize_request
    header = request.headers['Authorization']
    header = header.split(' ').last if header
    begin
      @decoded = JsonWebToken.decode(header)
      @current_user = User.find(@decoded[:user_id])
    rescue ActiveRecord::RecordNotFound => e
      render json: { errors: e.message }, status: :unauthorized
    rescue JWT::DecodeError => e
      render json: { errors: e.message }, status: :unauthorized
    end
  end
end
