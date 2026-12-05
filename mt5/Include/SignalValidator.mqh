//+------------------------------------------------------------------+
//| Independent trade-proposal validation for JJ Trading EA           |
//+------------------------------------------------------------------+
#ifndef JJ_SIGNAL_VALIDATOR_MQH
#define JJ_SIGNAL_VALIDATOR_MQH

struct JJTradeProposal
  {
   string signal_id;
   string symbol;
   string direction;
   string strategy;
   long   timestamp;
   long   expires_at;
   double entry;
   double stop_loss;
   double take_profit;
   double risk_percent;
   int    signal_score;
   long   signal_epoch;
  };

bool JJ_ValidateProposal(const JJTradeProposal &proposal,
                         const string current_symbol,
                         const long server_time,
                         string &reason)
  {
   reason = "";
   if(proposal.signal_id == "")
     {
      reason = "signal ID is required";
      return(false);
     }
   if(proposal.symbol != current_symbol)
     {
      reason = "proposal symbol does not match active broker symbol";
      return(false);
     }
   if(proposal.direction != "buy" &&
      proposal.direction != "sell")
     {
      reason = "invalid proposal direction";
      return(false);
     }
   if(proposal.timestamp <= 0 ||
      proposal.expires_at <= proposal.timestamp ||
      proposal.expires_at <= server_time ||
      proposal.timestamp > server_time + 5 ||
      proposal.expires_at - proposal.timestamp > 90 ||
      proposal.signal_epoch <= 0)
     {
      reason = "proposal timestamp or expiration is invalid";
      return(false);
     }
   if(proposal.risk_percent <= 0.0 ||
      proposal.risk_percent > 1.0)
     {
      reason = "proposal risk percent is invalid";
      return(false);
     }
   if(proposal.signal_score < 85 || proposal.signal_score > 100)
     {
      reason = "proposal score is below minimum";
      return(false);
     }
   if(proposal.entry <= 0.0 ||
      proposal.stop_loss <= 0.0 ||
      proposal.take_profit <= 0.0)
     {
      reason = "proposal prices must be positive";
      return(false);
     }
   if(proposal.direction == "buy")
     {
      if(proposal.stop_loss >= proposal.entry ||
         proposal.take_profit <= proposal.entry)
        {
         reason = "buy SL/TP sides are invalid";
         return(false);
        }
     }
   else
     {
      if(proposal.stop_loss <= proposal.entry ||
         proposal.take_profit >= proposal.entry)
        {
         reason = "sell SL/TP sides are invalid";
         return(false);
        }
     }
   return(true);
  }

#endif
