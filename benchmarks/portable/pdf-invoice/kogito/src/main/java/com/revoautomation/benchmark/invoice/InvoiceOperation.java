package com.revoautomation.benchmark.invoice;

import java.sql.SQLException;
import java.util.LinkedHashMap;
import java.util.Map;
import java.util.Optional;
import java.util.regex.Pattern;

import javax.sql.DataSource;

import com.fasterxml.jackson.core.JsonProcessingException;
import com.fasterxml.jackson.core.type.TypeReference;
import com.fasterxml.jackson.databind.ObjectMapper;
import jakarta.enterprise.context.ApplicationScoped;
import jakarta.inject.Inject;

import org.kie.kogito.internal.process.workitem.KogitoWorkItem;
import org.kie.kogito.internal.process.workitem.KogitoWorkItemHandler;
import org.kie.kogito.internal.process.workitem.KogitoWorkItemManager;
import org.kie.kogito.internal.process.workitem.WorkItemTransition;
import org.kie.kogito.process.impl.DefaultWorkItemHandlerConfig;
import org.kie.kogito.process.workitems.impl.DefaultKogitoWorkItemHandler;

@ApplicationScoped
public class InvoiceOperation extends DefaultWorkItemHandlerConfig {
    private static final Pattern FUNCTION = Pattern.compile("p_[a-f0-9]{24}_op[0-9]+");
    private static final TypeReference<Map<String, Object>> JSON_MAP = new TypeReference<>() {};

    @Inject
    public InvoiceOperation(@io.quarkus.agroal.DataSource("actions") DataSource database, ObjectMapper json) {
        register("BenchmarkOperation", new DefaultKogitoWorkItemHandler() {
            @Override
            public Optional<WorkItemTransition> activateWorkItemHandler(
                    KogitoWorkItemManager manager, KogitoWorkItemHandler handler,
                    KogitoWorkItem item, WorkItemTransition transition) {
                Map<String, Object> output = execute(database, json, item);
                return Optional.of(completeTransition(ACTIVATED.getName(), Map.of("Result", output)));
            }
        });
    }

    private static Map<String, Object> execute(DataSource database, ObjectMapper json, KogitoWorkItem item) {
        String function = (String) item.getParameter("Operation");
        String node = (String) item.getParameter("Node");
        if (function == null || !FUNCTION.matcher(function).matches()) {
            throw new IllegalArgumentException("Invalid compiled operation binding");
        }
        Map<String, Object> state = json.convertValue(item.getParameter("Input"), JSON_MAP);
        Map<String, Object> input = new LinkedHashMap<>(state);
        Object request = input.remove("benchmarkRequestId");
        if (!(request instanceof String key) || key.isEmpty() || key.length() > 100) {
            throw new IllegalArgumentException("Invalid benchmarkRequestId");
        }

        // The BPMN binding carries an allowlisted generated identifier. Payloads are JDBC parameters.
        String sql = "SELECT workflow_bench." + function + "(CAST(? AS jsonb), ?)";
        try (var connection = database.getConnection(); var statement = connection.prepareStatement(sql)) {
            if (!connection.getAutoCommit()) {
                throw new IllegalStateException("Benchmark operations require an auto-commit connection");
            }
            statement.setString(1, json.writeValueAsString(input));
            statement.setString(2, key + ":BPMN-PDF-INVOICE:" + node);
            try (var result = statement.executeQuery()) {
                if (!result.next()) {
                    throw new IllegalStateException("Benchmark operation returned no result");
                }
                state.putAll(json.readValue(result.getString(1), JSON_MAP));
                return state;
            }
        } catch (SQLException | JsonProcessingException error) {
            throw new IllegalStateException("Benchmark operation failed at " + node, error);
        }
    }
}
