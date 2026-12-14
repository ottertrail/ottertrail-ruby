# frozen_string_literal: true

# This file is generated from test/openapi.json by script/generate_operations.rb.
# Do not change it by hand: change the script or the file, then run `bundle exec rake generate`.

module Ottertrail
  class Client
    # Projects.
    #
    # Lists the projects (sites and apps) that the key can read, with each one's ID, name, timezone,
    # sites, and last event time.
    #
    # https://ottertrail.dev/docs/api/projects/list-projects
    def list_projects
      request(:get, "/api/v1/projects")
    end

    # Create a project.
    #
    # Creates a project with a name, a timezone, and sites, and returns its ID and public key. The
    # plan limits how many projects an instance has.
    #
    # Needs an API key with Read and write.
    #
    # https://ottertrail.dev/docs/api/projects/create-project
    def create_project(body)
      request(:post, "/api/v1/projects", body)
    end

    # Environments and releases.
    #
    # Lists a project's environments and releases, with their event counts, production first, then
    # by their latest event. Each environment has its 50 newest releases.
    #
    # https://ottertrail.dev/docs/api/projects/list-environments
    def list_environments(project_id)
      request(:get, "/api/v1/projects/#{segment(project_id)}/events")
    end

    # Add a site.
    #
    # Adds one site to a project's allowed sites so its pages can send events. A person confirms it
    # before monitors check it.
    #
    # Needs an API key with Read and write.
    #
    # https://ottertrail.dev/docs/api/projects/add-site
    def add_site(project_id, body)
      request(:post, "/api/v1/projects/#{segment(project_id)}/sites", body)
    end

    # Project settings.
    #
    # Returns a project's settings, sites, unconfirmed sites, public key, tracking switches, and
    # filters. Only a person changes settings other than the name and new sites.
    #
    # Needs an API key with Read and write.
    #
    # https://ottertrail.dev/docs/api/projects/project-settings
    def project_settings(project_id)
      request(:get, "/api/v1/projects/#{segment(project_id)}")
    end

    # Rename a project.
    #
    # Gives a project a new name.
    #
    # Needs an API key with Read and write.
    #
    # https://ottertrail.dev/docs/api/projects/rename-project
    def rename_project(project_id, body)
      request(:patch, "/api/v1/projects/#{segment(project_id)}", body)
    end

    # Change a note.
    #
    # Changes the text of a note that this API key wrote. Read note IDs from the error, alert, or
    # incident history.
    #
    # Needs an API key with Read and write.
    #
    # https://ottertrail.dev/docs/api/projects/edit-note
    def edit_note(project_id, note_id, body)
      request(:patch, "/api/v1/projects/#{segment(project_id)}/notes/#{segment(note_id)}", body)
    end

    # People who can be assigned.
    #
    # Lists the owners and editors who can be assigned a project's errors, alerts, and incidents,
    # with their member IDs.
    #
    # Needs an API key with Read and write.
    #
    # https://ottertrail.dev/docs/api/projects/list-assignable-people
    def list_assignable_people(project_id)
      request(:get, "/api/v1/projects/#{segment(project_id)}/people")
    end

    # Web analytics.
    #
    # Returns a project's visitors, sessions, page views, bounce rate, session duration, chart, and
    # top pages, sources, campaigns, events, locations, and devices.
    #
    # https://ottertrail.dev/docs/api/analytics/web-analytics
    def web_analytics(project_id, query = {})
      request(:get, "/api/v1/projects/#{segment(project_id)}/report", query)
    end

    # Web analytics list.
    #
    # Returns up to 10,000 rows of one web analytics list, as pages, sources, countries, or events.
    #
    # https://ottertrail.dev/docs/api/analytics/web-analytics-list
    def web_analytics_list(project_id, query = {})
      request(:get, "/api/v1/projects/#{segment(project_id)}/report/list", query)
    end

    # Filter values.
    #
    # Returns the values that one filter can take, as the pages or countries seen.
    #
    # https://ottertrail.dev/docs/api/analytics/filter-values
    def filter_values(project_id, query = {})
      request(:get, "/api/v1/projects/#{segment(project_id)}/report/choices", query)
    end

    # Right now.
    #
    # Returns the number of visitors on the site in the last 5 minutes.
    #
    # https://ottertrail.dev/docs/api/analytics/right-now
    def right_now(project_id, query = {})
      request(:get, "/api/v1/projects/#{segment(project_id)}/report/now", query)
    end

    # Custom events.
    #
    # Returns the site's custom events, with their counts.
    #
    # https://ottertrail.dev/docs/api/analytics/custom-events
    def custom_events(project_id, query = {})
      request(:get, "/api/v1/projects/#{segment(project_id)}/report/events", query)
    end

    # Custom event.
    #
    # Returns one custom event's counts, chart, properties with their top values, pages, sources,
    # and devices.
    #
    # https://ottertrail.dev/docs/api/analytics/custom-event
    def custom_event(project_id, query = {})
      request(:get, "/api/v1/projects/#{segment(project_id)}/report/event", query)
    end

    # Custom event list.
    #
    # Returns up to 10,000 rows of one list of a custom event.
    #
    # https://ottertrail.dev/docs/api/analytics/custom-event-list
    def custom_event_list(project_id, query = {})
      request(:get, "/api/v1/projects/#{segment(project_id)}/report/event/list", query)
    end

    # Goals.
    #
    # Lists a project's goals, with their IDs. A goal is a page, an event, a link, or a file.
    #
    # https://ottertrail.dev/docs/api/analytics/list-goals
    def list_goals(project_id)
      request(:get, "/api/v1/projects/#{segment(project_id)}/goals")
    end

    # Create a goal.
    #
    # Creates a goal that reports count in visitors, including past days. A project has at most 20
    # goals.
    #
    # Needs an API key with Read and write.
    #
    # https://ottertrail.dev/docs/api/analytics/create-goal
    def create_goal(project_id, body)
      request(:post, "/api/v1/projects/#{segment(project_id)}/goals", body)
    end

    # Funnels.
    #
    # Lists a project's funnels, with their IDs and steps.
    #
    # https://ottertrail.dev/docs/api/analytics/list-funnels
    def list_funnels(project_id)
      request(:get, "/api/v1/projects/#{segment(project_id)}/funnels")
    end

    # Create a funnel.
    #
    # Creates a funnel of 2 to 8 ordered steps, counted by visitors in one session. A project has at
    # most 20 funnels.
    #
    # Needs an API key with Read and write.
    #
    # https://ottertrail.dev/docs/api/analytics/create-funnel
    def create_funnel(project_id, body)
      request(:post, "/api/v1/projects/#{segment(project_id)}/funnels", body)
    end

    # Funnel.
    #
    # Returns how many visitors reached each step of a funnel, in order, in one session.
    #
    # https://ottertrail.dev/docs/api/analytics/funnel
    def funnel(project_id, query = {})
      request(:get, "/api/v1/projects/#{segment(project_id)}/report/funnel", query)
    end

    # Journeys.
    #
    # Returns the most common paths through sessions, of 2 to 5 steps, counted by session.
    #
    # https://ottertrail.dev/docs/api/analytics/journeys
    def journeys(project_id, query = {})
      request(:get, "/api/v1/projects/#{segment(project_id)}/report/journeys", query)
    end

    # Experiments.
    #
    # Returns a project's A/B tests, with each variant's sessions, conversions, and change from the
    # baseline, with a 95% confidence interval.
    #
    # https://ottertrail.dev/docs/api/analytics/experiments
    def experiments(project_id, query = {})
      request(:get, "/api/v1/projects/#{segment(project_id)}/experiments", query)
    end

    # Choose an experiment's goal and base.
    #
    # Chooses the goal and base variant for an experiment.
    #
    # Needs an API key with Read and write.
    #
    # https://ottertrail.dev/docs/api/analytics/set-experiment
    def set_experiment(project_id, body)
      request(:put, "/api/v1/projects/#{segment(project_id)}/experiments", body)
    end

    # Speed.
    #
    # Returns the 75th percentile and Google's ratings for LCP, INP, CLS, FCP, and TTFB. It shows
    # LCP, INP, and CLS by day, device, and page.
    #
    # https://ottertrail.dev/docs/api/analytics/speed
    def speed(project_id, query = {})
      request(:get, "/api/v1/projects/#{segment(project_id)}/report/speed", query)
    end

    # Segments.
    #
    # Lists a project's saved segments and your personal segments, with their IDs, names, filters,
    # and `updatedAt` values.
    #
    # Needs an API key with Read and write.
    #
    # https://ottertrail.dev/docs/api/analytics/list-segments
    def list_segments(project_id)
      request(:get, "/api/v1/projects/#{segment(project_id)}/segments")
    end

    # Create a personal segment.
    #
    # Saves report filters as a personal segment that only you see.
    #
    # Needs an API key with Read and write.
    #
    # https://ottertrail.dev/docs/api/analytics/create-personal-segment
    def create_personal_segment(project_id, body)
      request(:post, "/api/v1/projects/#{segment(project_id)}/segments/personal", body)
    end

    # Change a personal segment.
    #
    # Changes one of your personal segments. Send its whole `name`, `filters`, and `updatedAt` from
    # `GET /api/v1/projects/:projectId/segments`.
    #
    # Needs an API key with Read and write.
    #
    # https://ottertrail.dev/docs/api/analytics/update-personal-segment
    def update_personal_segment(project_id, segment_id, body)
      request(:put, "/api/v1/projects/#{segment(project_id)}/segments/personal/#{segment(segment_id)}", body)
    end

    # Create a project segment.
    #
    # Saves report filters as a project segment that everyone who opens the project sees.
    #
    # Needs an API key with Read and write.
    #
    # https://ottertrail.dev/docs/api/analytics/create-project-segment
    def create_project_segment(project_id, body)
      request(:post, "/api/v1/projects/#{segment(project_id)}/segments/project", body)
    end

    # Change a project segment.
    #
    # Changes a project segment. Send its whole `name`, `filters`, and `updatedAt` from `GET
    # /api/v1/projects/:projectId/segments`.
    #
    # Needs an API key with Read and write.
    #
    # https://ottertrail.dev/docs/api/analytics/update-project-segment
    def update_project_segment(project_id, segment_id, body)
      request(:put, "/api/v1/projects/#{segment(project_id)}/segments/project/#{segment(segment_id)}", body)
    end

    # Change a goal.
    #
    # Changes a goal from `GET /api/v1/projects/:projectId/goals`. Send its whole `name` and `step`.
    #
    # Needs an API key with Read and write.
    #
    # https://ottertrail.dev/docs/api/analytics/update-goal
    def update_goal(project_id, goal_id, body)
      request(:put, "/api/v1/projects/#{segment(project_id)}/goals/#{segment(goal_id)}", body)
    end

    # Change a funnel.
    #
    # Changes a funnel from `GET /api/v1/projects/:projectId/funnels`. Send its whole `name` and
    # `steps`.
    #
    # Needs an API key with Read and write.
    #
    # https://ottertrail.dev/docs/api/analytics/update-funnel
    def update_funnel(project_id, funnel_id, body)
      request(:put, "/api/v1/projects/#{segment(project_id)}/funnels/#{segment(funnel_id)}", body)
    end

    # End an experiment.
    #
    # Ends an experiment in every environment so its counts stop at this moment. Ending it again
    # keeps the first end time.
    #
    # Needs an API key with Read and write.
    #
    # https://ottertrail.dev/docs/api/analytics/end-experiment
    def end_experiment(project_id, body)
      request(:post, "/api/v1/projects/#{segment(project_id)}/experiments/end", body)
    end

    # Resume an experiment.
    #
    # Resumes an ended experiment so it counts its whole run again, including events after its end.
    #
    # Needs an API key with Read and write.
    #
    # https://ottertrail.dev/docs/api/analytics/resume-experiment
    def resume_experiment(project_id, body)
      request(:post, "/api/v1/projects/#{segment(project_id)}/experiments/resume", body)
    end

    # Errors.
    #
    # Returns a project's error groups from browsers and servers, with each group's message, count,
    # affected users, and first and last time seen.
    #
    # https://ottertrail.dev/docs/api/errors/list-errors
    def list_errors(project_id, query = {})
      request(:get, "/api/v1/projects/#{segment(project_id)}/errors", query)
    end

    # Error.
    #
    # Returns one error group's latest stack trace, daily counts, browsers, releases, and trace and
    # replay IDs.
    #
    # https://ottertrail.dev/docs/api/errors/error
    def error(project_id, fingerprint, query = {})
      request(:get, "/api/v1/projects/#{segment(project_id)}/errors/#{segment(fingerprint)}", query)
    end

    # Resolve, ignore, or reopen an error.
    #
    # Sets an error group from `GET /api/v1/projects/:projectId/errors` to `resolved`, `ignored`, or
    # `unresolved`. People on the error receive an email.
    #
    # Needs an API key with Read and write.
    #
    # https://ottertrail.dev/docs/api/errors/set-error-status
    def set_error_status(project_id, fingerprint, body)
      request(:patch, "/api/v1/projects/#{segment(project_id)}/errors/#{segment(fingerprint)}", body)
    end

    # Error history.
    #
    # Returns an error group's history, oldest first: status changes, assignees, notes with their
    # IDs, and when it returned.
    #
    # Needs an API key with Read and write.
    #
    # https://ottertrail.dev/docs/api/errors/error-history
    def error_history(project_id, fingerprint)
      request(:get, "/api/v1/projects/#{segment(project_id)}/errors/#{segment(fingerprint)}/activity")
    end

    # Write a note on an error.
    #
    # Writes a note of up to 2,000 characters on an error group. People on the error receive an
    # email.
    #
    # Needs an API key with Read and write.
    #
    # https://ottertrail.dev/docs/api/errors/add-error-note
    def add_error_note(project_id, fingerprint, body)
      request(:post, "/api/v1/projects/#{segment(project_id)}/errors/#{segment(fingerprint)}/notes", body)
    end

    # Assign an error.
    #
    # Assigns an error group to a person from `GET /api/v1/projects/:projectId/people`, or removes
    # its assignee with `null`. The assignee receives an email.
    #
    # Needs an API key with Read and write.
    #
    # https://ottertrail.dev/docs/api/errors/assign-error
    def assign_error(project_id, fingerprint, body)
      request(:put, "/api/v1/projects/#{segment(project_id)}/errors/#{segment(fingerprint)}/assignee", body)
    end

    # Logs.
    #
    # Returns a project's OpenTelemetry log lines, newest first. Ottertrail keeps log lines for 30
    # days.
    #
    # https://ottertrail.dev/docs/api/telemetry/search-logs
    def search_logs(project_id, query = {})
      request(:get, "/api/v1/projects/#{segment(project_id)}/logs", query)
    end

    # Traces.
    #
    # Returns a project's OpenTelemetry traces, newest first. Ottertrail keeps traces for 30 days.
    #
    # https://ottertrail.dev/docs/api/telemetry/list-traces
    def list_traces(project_id, query = {})
      request(:get, "/api/v1/projects/#{segment(project_id)}/traces", query)
    end

    # Trace.
    #
    # Returns one trace's spans, with their services, start times, durations, statuses, and
    # attributes.
    #
    # https://ottertrail.dev/docs/api/telemetry/trace
    def trace(project_id, trace_id)
      request(:get, "/api/v1/projects/#{segment(project_id)}/traces/#{segment(trace_id)}")
    end

    # Trace logs.
    #
    # Returns one trace's log lines in time order, 50 at a time.
    #
    # https://ottertrail.dev/docs/api/telemetry/trace-logs
    def trace_logs(project_id, trace_id, query = {})
      request(:get, "/api/v1/projects/#{segment(project_id)}/traces/#{segment(trace_id)}/logs", query)
    end

    # Services.
    #
    # Returns a project's OpenTelemetry services, each with its requests, errors, and latency.
    #
    # https://ottertrail.dev/docs/api/telemetry/list-services
    def list_services(project_id, query = {})
      request(:get, "/api/v1/projects/#{segment(project_id)}/services", query)
    end

    # Service.
    #
    # Returns one service's routes, with each route's requests, failed requests, and latency
    # percentiles, and the service's charts.
    #
    # https://ottertrail.dev/docs/api/telemetry/service
    def service(project_id, service, query = {})
      request(:get, "/api/v1/projects/#{segment(project_id)}/services/#{segment(service)}", query)
    end

    # Databases.
    #
    # Returns the databases that a project's services call, each with its queries, time, and errors.
    #
    # https://ottertrail.dev/docs/api/telemetry/list-databases
    def list_databases(project_id, query = {})
      request(:get, "/api/v1/projects/#{segment(project_id)}/databases", query)
    end

    # Database.
    #
    # Returns one database's query shapes (SQL without values), each with its calls, total time, and
    # latency percentiles.
    #
    # https://ottertrail.dev/docs/api/telemetry/database
    def database(project_id, query = {})
      request(:get, "/api/v1/projects/#{segment(project_id)}/databases/database", query)
    end

    # Query shape.
    #
    # Returns one query shape's chart and slowest calls. Slow calls cover at most the last 30 days.
    #
    # https://ottertrail.dev/docs/api/telemetry/query-shape
    def query_shape(project_id, query = {})
      request(:get, "/api/v1/projects/#{segment(project_id)}/databases/shape", query)
    end

    # Metrics.
    #
    # Lists a project's OpenTelemetry metrics, with their kinds, units, and services.
    #
    # https://ottertrail.dev/docs/api/telemetry/list-metrics
    def list_metrics(project_id, query = {})
      request(:get, "/api/v1/projects/#{segment(project_id)}/metrics", query)
    end

    # Metric.
    #
    # Returns one metric, by its attributes: values, sums, or histogram percentiles.
    #
    # https://ottertrail.dev/docs/api/telemetry/metric
    def metric(project_id, query = {})
      request(:get, "/api/v1/projects/#{segment(project_id)}/metrics/metric", query)
    end

    # Hosts.
    #
    # Returns a project's hosts, from the OpenTelemetry Collector's host metrics, with each host's
    # CPU, memory, disk use, and load.
    #
    # https://ottertrail.dev/docs/api/telemetry/list-hosts
    def list_hosts(project_id, query = {})
      request(:get, "/api/v1/projects/#{segment(project_id)}/hosts", query)
    end

    # Host.
    #
    # Returns one host's CPU, memory, disk, network, and load charts.
    #
    # https://ottertrail.dev/docs/api/telemetry/host
    def host(project_id, query = {})
      request(:get, "/api/v1/projects/#{segment(project_id)}/hosts/host", query)
    end

    # Monitors.
    #
    # Returns a project's monitors, with each one's state, whether it is paused, and its uptime.
    #
    # https://ottertrail.dev/docs/api/uptime/list-checks
    def list_checks(project_id)
      request(:get, "/api/v1/projects/#{segment(project_id)}/checks")
    end

    # Create a monitor.
    #
    # Creates an `http` or `heartbeat` uptime monitor. The plan limits how many monitors a project
    # has.
    #
    # Needs an API key with Read and write.
    #
    # https://ottertrail.dev/docs/api/uptime/create-check
    def create_check(project_id, body)
      request(:post, "/api/v1/projects/#{segment(project_id)}/checks", body)
    end

    # Checks.
    #
    # Returns one monitor's response times and failures, with their causes. A heartbeat returns its
    # uptime.
    #
    # https://ottertrail.dev/docs/api/uptime/check-results
    def check_results(project_id, check_id, query = {})
      request(:get, "/api/v1/projects/#{segment(project_id)}/checks/#{segment(check_id)}/results", query)
    end

    # Monitor incidents.
    #
    # Returns one monitor's incidents, with when each started, when it ended, and why.
    #
    # https://ottertrail.dev/docs/api/uptime/check-incidents
    def check_incidents(project_id, check_id, query = {})
      request(:get, "/api/v1/projects/#{segment(project_id)}/checks/#{segment(check_id)}/incidents", query)
    end

    # Recent alerts.
    #
    # Returns a project's alert rules, the instance's notification channels, and the project's 50
    # most recent alerts.
    #
    # https://ottertrail.dev/docs/api/uptime/recent-alerts
    def recent_alerts(project_id, query = {})
      request(:get, "/api/v1/projects/#{segment(project_id)}/alerts", query)
    end

    # Change a monitor.
    #
    # Changes or resumes an uptime monitor from `GET /api/v1/projects/:projectId/checks`. Send only
    # the fields to change.
    #
    # Needs an API key with Read and write.
    #
    # https://ottertrail.dev/docs/api/uptime/update-check
    def update_check(project_id, check_id, body)
      request(:patch, "/api/v1/projects/#{segment(project_id)}/checks/#{segment(check_id)}", body)
    end

    # Heartbeat ping URL.
    #
    # Returns a heartbeat monitor's ping URL, which its job requests on success or with `/fail` on
    # failure. Every read writes to the audit log.
    #
    # Needs an API key with Read and write.
    #
    # https://ottertrail.dev/docs/api/uptime/ping-url
    def ping_url(project_id, check_id)
      request(:get, "/api/v1/projects/#{segment(project_id)}/checks/#{segment(check_id)}/ping-url")
    end

    # Create an alert rule.
    #
    # Creates an alert rule that notifies its channels when it fires. A project has at most 50 alert
    # rules.
    #
    # Needs an API key with Read and write.
    #
    # https://ottertrail.dev/docs/api/uptime/create-alert-rule
    def create_alert_rule(project_id, body)
      request(:post, "/api/v1/projects/#{segment(project_id)}/alert-rules", body)
    end

    # Change an alert rule.
    #
    # Changes an alert rule from `GET /api/v1/projects/:projectId/alerts`. Send its whole `name`,
    # `kind`, `settings`, and `channelIds`.
    #
    # Needs an API key with Read and write.
    #
    # https://ottertrail.dev/docs/api/uptime/update-alert-rule
    def update_alert_rule(project_id, rule_id, body)
      request(:put, "/api/v1/projects/#{segment(project_id)}/alert-rules/#{segment(rule_id)}", body)
    end

    # Alert.
    #
    # Returns one alert from `GET /api/v1/projects/:projectId/alerts`, with its firing state,
    # acknowledgement, assignee, and history with note IDs.
    #
    # Needs an API key with Read and write.
    #
    # https://ottertrail.dev/docs/api/uptime/alert-details
    def alert_details(project_id, alert_id)
      request(:get, "/api/v1/projects/#{segment(project_id)}/alerts/#{segment(alert_id)}")
    end

    # Incident.
    #
    # Returns one monitor incident from `GET /api/v1/projects/:projectId/checks/:checkId/incidents`,
    # with its open state, acknowledgement, assignee, and history with note IDs.
    #
    # Needs an API key with Read and write.
    #
    # https://ottertrail.dev/docs/api/uptime/incident-details
    def incident_details(project_id, check_id, incident_id)
      request(:get, "/api/v1/projects/#{segment(project_id)}/checks/#{segment(check_id)}/incidents/#{segment(incident_id)}")
    end

    # Write a note on an alert.
    #
    # Writes a note of up to 2,000 characters on an alert. People on the alert receive an email.
    #
    # Needs an API key with Read and write.
    #
    # https://ottertrail.dev/docs/api/uptime/add-alert-note
    def add_alert_note(project_id, alert_id, body)
      request(:post, "/api/v1/projects/#{segment(project_id)}/alerts/#{segment(alert_id)}/notes", body)
    end

    # Write a note on an incident.
    #
    # Writes a note of up to 2,000 characters on an incident. People on the incident receive an
    # email.
    #
    # Needs an API key with Read and write.
    #
    # https://ottertrail.dev/docs/api/uptime/add-incident-note
    def add_incident_note(project_id, check_id, incident_id, body)
      request(:post, "/api/v1/projects/#{segment(project_id)}/checks/#{segment(check_id)}/incidents/#{segment(incident_id)}/notes", body)
    end

    # Assign an alert.
    #
    # Assigns an alert to a person from `GET /api/v1/projects/:projectId/people`, or removes its
    # assignee with `null`. You cannot assign a new or returning error alert.
    #
    # Needs an API key with Read and write.
    #
    # https://ottertrail.dev/docs/api/uptime/assign-alert
    def assign_alert(project_id, alert_id, body)
      request(:put, "/api/v1/projects/#{segment(project_id)}/alerts/#{segment(alert_id)}/assignee", body)
    end

    # Assign an incident.
    #
    # Assigns an incident to a person from `GET /api/v1/projects/:projectId/people`, or removes its
    # assignee with `null`. The assignee receives an email.
    #
    # Needs an API key with Read and write.
    #
    # https://ottertrail.dev/docs/api/uptime/assign-incident
    def assign_incident(project_id, check_id, incident_id, body)
      request(:put, "/api/v1/projects/#{segment(project_id)}/checks/#{segment(check_id)}/incidents/#{segment(incident_id)}/assignee", body)
    end

    # Acknowledge an alert.
    #
    # Acknowledges a firing alert and assigns it to the key's person when unassigned. People on the
    # alert receive an email.
    #
    # Needs an API key with Read and write.
    #
    # https://ottertrail.dev/docs/api/uptime/acknowledge-alert
    def acknowledge_alert(project_id, alert_id, body)
      request(:put, "/api/v1/projects/#{segment(project_id)}/alerts/#{segment(alert_id)}/acknowledgement", body)
    end

    # Acknowledge an incident.
    #
    # Acknowledges an open incident and assigns it to the key's person when unassigned. People on
    # the incident receive an email.
    #
    # Needs an API key with Read and write.
    #
    # https://ottertrail.dev/docs/api/uptime/acknowledge-incident
    def acknowledge_incident(project_id, check_id, incident_id, body)
      request(:put, "/api/v1/projects/#{segment(project_id)}/checks/#{segment(check_id)}/incidents/#{segment(incident_id)}/acknowledgement", body)
    end

    # Users.
    #
    # Returns a project's known users, each with an ID, an event count, and the first and last time
    # seen.
    #
    # https://ottertrail.dev/docs/api/users/list-users
    def list_users(project_id, query = {})
      request(:get, "/api/v1/projects/#{segment(project_id)}/users", query)
    end

    # User.
    #
    # Returns one known user's events, newest first, 50 at a time, with their pages, locations,
    # browsers, and systems.
    #
    # https://ottertrail.dev/docs/api/users/user
    def user(project_id, query = {})
      request(:get, "/api/v1/projects/#{segment(project_id)}/user", query)
    end

    # Retention.
    #
    # Groups known users by the week of their first event, over the last 13 weeks. Returns each
    # group's size and how many returned in each later week.
    #
    # https://ottertrail.dev/docs/api/users/retention
    def retention(project_id, query = {})
      request(:get, "/api/v1/projects/#{segment(project_id)}/users/retention", query)
    end

    # Sessions.
    #
    # Lists a project's sessions, newest first, 50 a page, for days that still keep events. Each has
    # its pages, counts, source, location, device, and user.
    #
    # https://ottertrail.dev/docs/api/users/list-visits
    def list_visits(project_id, query = {})
      request(:get, "/api/v1/projects/#{segment(project_id)}/visits/list", query)
    end

    # Session.
    #
    # Returns up to 1,000 of one session's steps in time order: page views, custom events, outbound
    # links, downloads, not found pages, and errors.
    #
    # https://ottertrail.dev/docs/api/users/visit
    def visit(project_id, query = {})
      request(:get, "/api/v1/projects/#{segment(project_id)}/visit", query)
    end

    # Audit log.
    #
    # Returns the instance's audit log, newest first, 50 entries a page. It records who did what,
    # when, in which project, and with which key.
    #
    # Needs an API key with Read and write.
    #
    # https://ottertrail.dev/docs/api/instance/audit-log
    def audit_log(query = {})
      request(:get, "/api/v1/audit-log", query)
    end

    # Usage.
    #
    # Returns the instance's plan usage and limits this month for events, telemetry, source maps,
    # replays, projects, and members. `members` includes owners and open invites.
    #
    # Needs an API key with Read and write.
    #
    # https://ottertrail.dev/docs/api/instance/usage
    def usage
      request(:get, "/api/v1/usage")
    end
  end
end
