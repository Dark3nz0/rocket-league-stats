package com.thursdayrl.audit;

import jakarta.annotation.PostConstruct;
import jakarta.persistence.EntityManagerFactory;
import java.util.*;
import org.hibernate.engine.spi.SessionFactoryImplementor;
import org.hibernate.event.service.spi.EventListenerRegistry;
import org.hibernate.event.spi.*;
import org.hibernate.persister.entity.AbstractEntityPersister;
import org.hibernate.persister.entity.EntityPersister;
import org.hibernate.type.CompositeType;
import org.springframework.stereotype.Component;

/**
 * Audits JPA writes of the audited entities. Old row is read just before Hibernate's UPDATE/DELETE runs,
 * the new row right after, so the log holds real column values (not Java field names).
 */
@Component
public class EntityAuditListener implements PreUpdateEventListener, PostUpdateEventListener,
        PostInsertEventListener, PreDeleteEventListener, PostDeleteEventListener {

    private static final Set<String> AUDITED = Set.of("players", "teams", "team_names", "assets", "matches",
            "match_player_stats");

    private final EntityManagerFactory emf;
    private final AuditLog audit;
    private final ThreadLocal<Map<Object, Map<String, Map<String, Object>>>> pending = ThreadLocal.withInitial(IdentityHashMap::new);

    public EntityAuditListener(EntityManagerFactory emf, AuditLog audit) { this.emf = emf; this.audit = audit; }

    @PostConstruct
    void register() {
        var reg = emf.unwrap(SessionFactoryImplementor.class).getServiceRegistry().getService(EventListenerRegistry.class);
        reg.appendListeners(EventType.PRE_UPDATE, this);
        reg.appendListeners(EventType.POST_UPDATE, this);
        reg.appendListeners(EventType.POST_INSERT, this);
        reg.appendListeners(EventType.PRE_DELETE, this);
        reg.appendListeners(EventType.POST_DELETE, this);
    }

    @Override public boolean onPreUpdate(PreUpdateEvent e) { remember(e.getPersister(), e.getId(), e.getEntity(), e.getSession()); return false; }
    @Override public boolean onPreDelete(PreDeleteEvent e) { remember(e.getPersister(), e.getId(), e.getEntity(), e.getSession()); return false; }

    @Override public void onPostInsert(PostInsertEvent e) {
        var t = table(e.getPersister());
        if (t == null) return;
        var cols = idColumns(e.getPersister());
        var now = audit.rows(t, cols, where(cols), values(e.getPersister(), e.getId(), e.getSession()));
        audit.diff(t, Map.of(), now);
    }

    @Override public void onPostUpdate(PostUpdateEvent e) {
        var t = table(e.getPersister());
        if (t == null) return;
        var cols = idColumns(e.getPersister());
        var before = pending.get().remove(e.getEntity());
        var now = audit.rows(t, cols, where(cols), values(e.getPersister(), e.getId(), e.getSession()));
        audit.diff(t, before == null ? Map.of() : before, now);
    }

    @Override public void onPostDelete(PostDeleteEvent e) {
        var t = table(e.getPersister());
        if (t == null) return;
        var before = pending.get().remove(e.getEntity());
        audit.diff(t, before == null ? Map.of() : before, Map.of());
    }

    @Override public boolean requiresPostCommitHandling(EntityPersister p) { return false; }

    private void remember(EntityPersister p, Object id, Object entity, org.hibernate.engine.spi.SharedSessionContractImplementor sess) {
        var t = table(p);
        if (t == null) return;
        var cols = idColumns(p);
        var rows = audit.rows(t, cols, where(cols), values(p, id, sess));
        pending.get().put(entity, rows);
    }

    private static String table(EntityPersister p) {
        if (p instanceof AbstractEntityPersister a) {
            String n = a.getTableName();
            return AUDITED.contains(n) ? n : null;
        }
        return null;
    }

    private static List<String> idColumns(EntityPersister p) {
        return Arrays.asList(((AbstractEntityPersister) p).getIdentifierColumnNames());
    }

    private static String where(List<String> cols) {
        StringJoiner j = new StringJoiner(" AND ");
        for (int i = 0; i < cols.size(); i++) j.add(cols.get(i) + " = :p" + i);
        return j.toString();
    }

    private static Map<String, Object> values(EntityPersister p, Object id, org.hibernate.engine.spi.SharedSessionContractImplementor sess) {
        Object[] vals;
        if (p.getIdentifierType() instanceof CompositeType ct) vals = ct.getPropertyValues(id, sess);
        else vals = new Object[] {id};
        Map<String, Object> m = new HashMap<>();
        for (int i = 0; i < vals.length; i++) m.put("p" + i, vals[i] instanceof Enum<?> en ? en.name() : vals[i]);
        return m;
    }
}
