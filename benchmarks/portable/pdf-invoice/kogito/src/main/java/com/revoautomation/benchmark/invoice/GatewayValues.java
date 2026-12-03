package com.revoautomation.benchmark.invoice;

import java.math.BigDecimal;

public final class GatewayValues {
    private GatewayValues() {}

    public static boolean matches(Object actual, Object expected, String operator) {
        int comparison;
        if (actual instanceof Number left && expected instanceof Number right) {
            comparison = new BigDecimal(left.toString()).compareTo(new BigDecimal(right.toString()));
        } else if (actual instanceof String left && expected instanceof String right) {
            comparison = left.compareTo(right);
        } else if (actual instanceof Boolean left && expected instanceof Boolean right) {
            comparison = left.compareTo(right);
        } else {
            return false;
        }
        return switch (operator) {
            case "eq" -> comparison == 0;
            case "ne" -> comparison != 0;
            case "lt" -> comparison < 0;
            case "le" -> comparison <= 0;
            case "gt" -> comparison > 0;
            case "ge" -> comparison >= 0;
            default -> throw new IllegalArgumentException("Unsupported gateway comparison: " + operator);
        };
    }
}
