package com.thursdayrl.assets;

import java.util.List;
import java.util.Optional;
import org.springframework.data.jpa.repository.JpaRepository;

public interface AssetRepository extends JpaRepository<Asset, Long> {
    Optional<Asset> findByProviderCodeAndStorageKey(String providerCode, String storageKey);
    List<Asset> findByProviderCode(String providerCode);
}
