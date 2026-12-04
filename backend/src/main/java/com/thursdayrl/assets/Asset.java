package com.thursdayrl.assets;

import jakarta.persistence.*;
import java.time.OffsetDateTime;

@Entity
@Table(name = "assets")
public class Asset {
    @Id @GeneratedValue(strategy = GenerationType.IDENTITY)
    private Long id;
    @Column(name = "provider_code", nullable = false)
    private String providerCode;
    @Column(name = "storage_key", nullable = false)
    private String storageKey;
    @Column(name = "content_type")
    private String contentType;
    @Column(name = "size_bytes")
    private Long sizeBytes;
    private String sha256;
    @Column(name = "created_at", insertable = false, updatable = false)
    private OffsetDateTime createdAt;

    protected Asset() {}

    public Asset(String providerCode, String storageKey, String contentType, Long sizeBytes, String sha256) {
        this.providerCode = providerCode; this.storageKey = storageKey;
        this.contentType = contentType; this.sizeBytes = sizeBytes; this.sha256 = sha256;
    }

    public void moveTo(String providerCode, String storageKey) {
        this.providerCode = providerCode; this.storageKey = storageKey;
    }

    public Long getId() { return id; }
    public String getProviderCode() { return providerCode; }
    public String getStorageKey() { return storageKey; }
    public String getContentType() { return contentType; }
    public Long getSizeBytes() { return sizeBytes; }
    public String getSha256() { return sha256; }
}
