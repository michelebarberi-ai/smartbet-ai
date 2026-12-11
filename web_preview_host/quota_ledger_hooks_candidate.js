'use strict';
// Candidate adapter for a trusted, parameterized PostgreSQL query executor.
// No connection string, credentials, migration, or default network access.
function createQuotaLedgerHooks({query}={}){
  if(typeof query!=='function')throw Error('QUERY_REQUIRED');
  return Object.freeze({
    async reserve(client){
      if(!['ios','web'].includes(client))throw Error('INVALID_CLIENT');
      const result=await query('SELECT web_quota_candidate.reserve($1::text)::text AS id',[client]);
      if(result?.rows?.length!==1)throw Error('INVALID_LEDGER_RESPONSE');
      const id=result.rows[0].id;
      if(id===null)return null;
      if(typeof id!=='string'||! /^[1-9][0-9]{0,18}$/.test(id))throw Error('INVALID_RESERVATION');
      return id;
    },
    async finish(id,{ok}={}){
      if(typeof id!=='string'||! /^[1-9][0-9]{0,18}$/.test(id)||typeof ok!=='boolean')
        throw Error('INVALID_COMPLETION');
      const result=await query('SELECT web_quota_candidate.finish($1::bigint,$2::boolean) AS done',[id,ok]);
      if(result?.rows?.length!==1||result.rows[0].done!==true)throw Error('COMPLETION_REJECTED');
    }
  });
}
module.exports={createQuotaLedgerHooks};
