# frozen_string_literal: true

module Conductor
  # A named alternate is a terminal choice for a specific primary. The caller
  # must confirm pre-start unavailability. No provider probe or retry occurs.
  module TaskFallback
    def manual_fallback(from:, client:, task:, reason: nil, inventory: nil, effort: nil, **constraints)
      raise ArgumentError, "manual fallback requires --reason" if reason.to_s.strip.empty?
      unless constraints.empty?
        raise ArgumentError, "manual fallback cannot replace explicit family, model or version constraints"
      end

      primary = select(client: client, task: task, effort: effort)
      raise ArgumentError, "manual fallback cannot replace a policy pin" if primary.fetch("pinned")
      if primary.fetch("model") != from
        raise ArgumentError, "#{from} is not the configured primary for #{task} at this effort"
      end
      alternate = @fallbacks.dig(client, from)
      raise ArgumentError, "no manual fallback configured for #{from}" unless alternate

      # The current inventory can omit the unavailable primary. Re-evaluate
      # the alternate against it, keeping the original reasoning effort.
      route = select(client: client, task: task, model: alternate, effort: primary.fetch("effort"),
                     reason: reason, inventory: inventory)
      route.merge("fallback_from" => from, "fallback_hops" => 1, "reason" => "Manual fallback from #{from}. #{route['reason']}")
    end

    private

    def validate_fallbacks!(client, catalog)
      @fallbacks.fetch(client, {}).each do |primary, alternate|
        unless catalog.key?(primary) && catalog.key?(alternate) && primary != alternate
          raise ArgumentError, "expected two distinct #{client} catalog IDs for fallback #{primary} -> #{alternate}"
        end
        if (catalog.fetch(primary).fetch("efforts") & catalog.fetch(alternate).fetch("efforts")).empty?
          raise ArgumentError, "no shared effort for fallback #{primary} -> #{alternate}"
        end
      end
    end
  end
end
