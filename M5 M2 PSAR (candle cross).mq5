//+------------------------------------------------------------------+
//|                        PSAR_BTCUSD_EA.mq5                        |
//|          Parabolic SAR Dual Timeframe EA - BTCUSD                |
//|          M5 Trend Filter + M2 Entry Trigger                      |
//|          Entry based on LIVE FORMING CANDLE close vs SAR         |
//+------------------------------------------------------------------+
#property copyright "Custom EA"
#property version   "1.07"
#property strict

#include <Trade\Trade.mqh>

//--- Input Parameters
input string          InpSymbol      = "BTCUSD";
input double          InpLotSize     = 0.01;
input double          InpTPDollars   = 2.0;
input double          InpSLDollars   = 1.0;
input double          InpSARStep     = 0.02;
input double          InpSARMax      = 0.2;
input ENUM_TIMEFRAMES InpTF_Filter   = PERIOD_M5;
input ENUM_TIMEFRAMES InpTF_Entry    = PERIOD_M2;

//--- Global Variables
CTrade trade;
int    sarHandleM5;
int    sarHandleM2;
bool   lastM2CandleAbove = false;
bool   lastM2CandleBelow = false;
bool   firstTick         = true;

//+------------------------------------------------------------------+
//| Convert dollar amount to price distance                           |
//+------------------------------------------------------------------+
double DollarToPrice(double dollars)
{
   double tickSize  = SymbolInfoDouble(InpSymbol, SYMBOL_TRADE_TICK_SIZE);
   double tickValue = SymbolInfoDouble(InpSymbol, SYMBOL_TRADE_TICK_VALUE);
   if(tickValue <= 0) return(0);
   return((dollars / (InpLotSize * tickValue)) * tickSize);
}

//+------------------------------------------------------------------+
//| Open a BUY order                                                  |
//+------------------------------------------------------------------+
void OpenBuy(double entryPrice, double sarLevel)
{
   int    digits = (int)SymbolInfoInteger(InpSymbol, SYMBOL_DIGITS);
   double slDist = DollarToPrice(InpSLDollars);
   double tpDist = DollarToPrice(InpTPDollars);
   double sl     = NormalizeDouble(entryPrice - slDist, digits);
   double tp     = NormalizeDouble(entryPrice + tpDist, digits);

   Print("BUY Order | Entry: ", entryPrice,
         " | SAR: ",  sarLevel,
         " | SL: ",   sl,
         " | TP: ",   tp);

   if(!trade.Buy(InpLotSize, InpSymbol, entryPrice, sl, tp, "PSAR M5/M2 BUY"))
      Print("BUY FAILED: ", trade.ResultRetcode(), " - ", trade.ResultRetcodeDescription());
   else
      Print("BUY SUCCESS | Ticket: ", trade.ResultOrder());
}

//+------------------------------------------------------------------+
//| Open a SELL order                                                 |
//+------------------------------------------------------------------+
void OpenSell(double entryPrice, double sarLevel)
{
   int    digits = (int)SymbolInfoInteger(InpSymbol, SYMBOL_DIGITS);
   double slDist = DollarToPrice(InpSLDollars);
   double tpDist = DollarToPrice(InpTPDollars);
   double sl     = NormalizeDouble(entryPrice + slDist, digits);
   double tp     = NormalizeDouble(entryPrice - tpDist, digits);

   Print("SELL Order | Entry: ", entryPrice,
         " | SAR: ",  sarLevel,
         " | SL: ",   sl,
         " | TP: ",   tp);

   if(!trade.Sell(InpLotSize, InpSymbol, entryPrice, sl, tp, "PSAR M5/M2 SELL"))
      Print("SELL FAILED: ", trade.ResultRetcode(), " - ", trade.ResultRetcodeDescription());
   else
      Print("SELL SUCCESS | Ticket: ", trade.ResultOrder());
}

//+------------------------------------------------------------------+
//| Expert initialization function                                    |
//+------------------------------------------------------------------+
int OnInit()
{
   if(!SymbolSelect(InpSymbol, true))
   {
      Print("ERROR: Symbol ", InpSymbol, " not found.");
      return(INIT_FAILED);
   }

   sarHandleM5 = iSAR(InpSymbol, InpTF_Filter, InpSARStep, InpSARMax);
   sarHandleM2 = iSAR(InpSymbol, InpTF_Entry,  InpSARStep, InpSARMax);

   if(sarHandleM5 == INVALID_HANDLE)
   {
      Print("ERROR: Failed to create M5 SAR handle.");
      return(INIT_FAILED);
   }

   if(sarHandleM2 == INVALID_HANDLE)
   {
      Print("ERROR: Failed to create M2 SAR handle.");
      return(INIT_FAILED);
   }

   trade.SetExpertMagicNumber(202501);
   trade.SetDeviationInPoints(50);
   trade.SetTypeFilling(ORDER_FILLING_IOC);
   trade.SetAsyncMode(false);

   Print("EA Initialized OK | Symbol: ", InpSymbol,
         " | SL($): ", InpSLDollars,
         " | TP($): ", InpTPDollars);

   firstTick = true;

   return(INIT_SUCCEEDED);
}

//+------------------------------------------------------------------+
//| Expert deinitialization function                                  |
//+------------------------------------------------------------------+
void OnDeinit(const int reason)
{
   if(sarHandleM5 != INVALID_HANDLE) IndicatorRelease(sarHandleM5);
   if(sarHandleM2 != INVALID_HANDLE) IndicatorRelease(sarHandleM2);
   Print("EA Deinitialized.");
}

//+------------------------------------------------------------------+
//| Expert tick function                                              |
//+------------------------------------------------------------------+
void OnTick()
{
   double ask = SymbolInfoDouble(InpSymbol, SYMBOL_ASK);
   double bid = SymbolInfoDouble(InpSymbol, SYMBOL_BID);
   if(ask <= 0 || bid <= 0) return;

   //--- STEP 1: Live forming M5 candle close
   double m5CloseBuffer[];
   ArraySetAsSeries(m5CloseBuffer, true);
   if(CopyClose(InpSymbol, InpTF_Filter, 0, 1, m5CloseBuffer) < 1) return;
   double m5CandleClose = m5CloseBuffer[0];

   //--- STEP 2: M5 SAR value
   double sarM5[];
   ArraySetAsSeries(sarM5, true);
   if(CopyBuffer(sarHandleM5, 0, 0, 3, sarM5) < 3) return;

   bool m5TrendBull = (m5CandleClose > sarM5[0]);
   bool m5TrendBear = (m5CandleClose < sarM5[0]);

   //--- STEP 3: Live forming M2 candle close
   double m2CloseBuffer[];
   ArraySetAsSeries(m2CloseBuffer, true);
   if(CopyClose(InpSymbol, InpTF_Entry, 0, 1, m2CloseBuffer) < 1) return;
   double m2CandleClose = m2CloseBuffer[0];

   //--- STEP 4: M2 SAR value
   double sarM2[];
   ArraySetAsSeries(sarM2, true);
   if(CopyBuffer(sarHandleM2, 0, 0, 3, sarM2) < 3) return;

   bool m2CandleAboveSAR = (m2CandleClose > sarM2[0]);
   bool m2CandleBelowSAR = (m2CandleClose < sarM2[0]);

   //--- STEP 5: First tick — initialise state only
   if(firstTick)
   {
      lastM2CandleAbove = m2CandleAboveSAR;
      lastM2CandleBelow = m2CandleBelowSAR;
      firstTick         = false;
      return;
   }

   //--- STEP 6: Detect M2 candle crossover of M2 SAR
   bool crossedAbove = (!lastM2CandleAbove && m2CandleAboveSAR);
   bool crossedBelow = (!lastM2CandleBelow && m2CandleBelowSAR);

   //--- STEP 7: Execute trades
   if(m5TrendBull && crossedAbove)
   {
      Print("BUY Signal | M5 Close=", m5CandleClose, " M5 SAR=", sarM5[0],
            " | M2 Close=", m2CandleClose, " M2 SAR=", sarM2[0]);
      OpenBuy(ask, sarM2[0]);
   }

   if(m5TrendBear && crossedBelow)
   {
      Print("SELL Signal | M5 Close=", m5CandleClose, " M5 SAR=", sarM5[0],
            " | M2 Close=", m2CandleClose, " M2 SAR=", sarM2[0]);
      OpenSell(bid, sarM2[0]);
   }

   //--- STEP 8: Update state for next tick
   lastM2CandleAbove = m2CandleAboveSAR;
   lastM2CandleBelow = m2CandleBelowSAR;
}
//+------------------------------------------------------------------+