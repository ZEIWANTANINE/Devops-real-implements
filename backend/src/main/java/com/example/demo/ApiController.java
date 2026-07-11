package com.example.demo;

import org.springframework.beans.factory.annotation.Value;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.RestController;

import java.util.HashMap;
import java.util.Map;

@RestController
public class ApiController {

    @Value("${INSTANCE_NAME:local}")
    private String instanceName;

    @GetMapping("/api/info")
    public Map<String, String> info() {
        Map<String, String> body = new HashMap<>();
        body.put("instance", instanceName);
        body.put("via", "Docker internal DNS → backend container");
        return body;
    }

    @GetMapping("/api/health")
    public Map<String, String> apiHealth() {
        Map<String, String> body = new HashMap<>();
        body.put("status", "UP");
        body.put("instance", instanceName);
        return body;
    }
}
