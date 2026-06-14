//+------------------------------------------------------------------+
//|                                          BTC_MA_Cross_M1.mq5      |
//|  Strategy:                                                        |
//|   - Symbol/Timeframe: BTC, M1                                     |
//|   - Indicator: Simple Moving Average, Period 60, Applied to Close|
//|   - BUY  : when current forming CANDLE's close crosses ABOVE MA  |
//|   - SELL : when current forming CANDLE's close crosses BELOW MA  |
//|   - Entry fires immediately (intra-candle), not at candle close  |
//|   - Lot size: 0.01 (fixed)                                        |
//|   - Take Profit = 200 pips, Stop Loss = 100 pips                 |
//+------------------------------------------------------------------+
#property copyright "Generated EA"
#property version   "1.00"
#property strict

#include <Trade\Trade.mqh>

//--------------------------- INPUTS ---------------------------------
input int    MA_Period               = 60;
input ENUM_MA_METHOD MA_Method       = MODE_SMA;
input ENUM_APPLIED_PRICE MA_AppliedPrice = PRICE_CLOSE;
input int    MA_Shift                = 0;

input double LotSize                 = 0.01;
input double TakeProfitPips          = 200;
input double StopLossPips            = 100;
input double PipSize                 = 1.0;

input bool   AllowMultiplePositions  = false;
input ulong  MagicNumber             = 123456;

//--------------------------- GLOBALS --------------------------------
CTrade trade;
int    maHandle  = INVALID_HANDLE;

double prevCandleClose = 0.0;
double prevMA          = 0.0;
bool   firstTick       = true;

//+------------------------------------------------------------------+
//| Expert initialization                                            |
//+------------------------------------------------------------------+
int OnInit()
  {
   maHandle = iMA(_Symbol, PERIOD_M1, MA_Period, MA_Shift, MA_Method, MA_AppliedPrice);

   if(maHandle == INVALID_HANDLE)
     {
      Print("Failed to create MA handle. Error: ", GetLastError());
      return(INIT_FAILED);
     }

   trade.SetExpertMagicNumber(MagicNumber);
   firstTick = true;

   return(INIT_SUCCEEDED);
  }

//+------------------------------------------------------------------+
//| Expert deinitialization                                          |
//+------------------------------------------------------------------+
void OnDeinit(const int reason)
  {
   if(maHandle != INVALID_HANDLE)
      IndicatorRelease(maHandle);
  }

//+------------------------------------------------------------------+
//| Count open positions for this EA on this symbol                  |
//+------------------------------------------------------------------+
int CountOpenPositions(int type = -1)
  {
   int count = 0;
   for(int i = PositionsTotal() - 1; i >= 0; i--)
     {
      ulong ticket = PositionGetTicket(i);
      if(ticket == 0) continue;
      if(PositionGetString(POSITION_SYMBOL) != _Symbol) continue;
      if(PositionGetInteger(POSITION_MAGIC) != (long)MagicNumber) continue;
      if(type == -1 || PositionGetInteger(POSITION_TYPE) == type)
         count++;
     }
   return(count);
  }

//+------------------------------------------------------------------+
//| Close all positions of a given type (or all if type = -1)        |
//+------------------------------------------------------------------+
void CloseAllPositions(int type = -1)
  {
   for(int i = PositionsTotal() - 1; i >= 0; i--)
     {
      ulong ticket = PositionGetTicket(i);
      if(ticket == 0) continue;
      if(PositionGetString(POSITION_SYMBOL) != _Symbol) continue;
      if(PositionGetInteger(POSITION_MAGIC) != (long)MagicNumber) continue;
      if(type == -1 || PositionGetInteger(POSITION_TYPE) == type)
         trade.PositionClose(ticket);
     }
  }

//+------------------------------------------------------------------+
//| Expert tick function                                             |
//+------------------------------------------------------------------+
void OnTick()
  {
   // STEP 1: Read the current forming candle's live Close price
   double closeBuffer[];
   ArraySetAsSeries(closeBuffer, true);
   if(CopyClose(_Symbol, PERIOD_M1, 0, 1, closeBuffer) <= 0)
      return;

   double currentCandleClose = closeBuffer[0];

   // STEP 2: Read the current MA value
   double maBuffer[];
   ArraySetAsSeries(maBuffer, true);
   if(CopyBuffer(maHandle, 0, 0, 1, maBuffer) <= 0)
      return;

   double currentMA = maBuffer[0];

   // STEP 3: On the very first tick, just initialize
   if(firstTick)
     {
      prevCandleClose = currentCandleClose;
      prevMA          = currentMA;
      firstTick       = false;
      return;
     }

   // STEP 4: Detect candle-close crossover of the MA
   bool crossedAbove = (prevCandleClose <= prevMA && currentCandleClose > currentMA);
   bool crossedBelow = (prevCandleClose >= prevMA && currentCandleClose < currentMA);

   int    digits     = (int)SymbolInfoInteger(_Symbol, SYMBOL_DIGITS);
   double slDistance = StopLossPips   * PipSize;
   double tpDistance = TakeProfitPips * PipSize;

   // STEP 5: Execute trades on crossover
   if(crossedAbove)
     {
      Print("Bullish candle cross: CandleClose=", currentCandleClose, " MA=", currentMA);

      if(CountOpenPositions(POSITION_TYPE_SELL) > 0)
         CloseAllPositions(POSITION_TYPE_SELL);

      if(AllowMultiplePositions || CountOpenPositions(POSITION_TYPE_BUY) == 0)
        {
         double ask = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
         double sl  = NormalizeDouble(ask - slDistance, digits);
         double tp  = NormalizeDouble(ask + tpDistance, digits);

         if(!trade.Buy(LotSize, _Symbol, ask, sl, tp, "MA Candle Cross Buy"))
            Print("Buy order failed. Error: ", GetLastError());
        }
     }
   else if(crossedBelow)
     {
      Print("Bearish candle cross: CandleClose=", currentCandleClose, " MA=", currentMA);

      if(CountOpenPositions(POSITION_TYPE_BUY) > 0)
         CloseAllPositions(POSITION_TYPE_BUY);

      if(AllowMultiplePositions || CountOpenPositions(POSITION_TYPE_SELL) == 0)
        {
         double bid = SymbolInfoDouble(_Symbol, SYMBOL_BID);
         double sl  = NormalizeDouble(bid + slDistance, digits);
         double tp  = NormalizeDouble(bid - tpDistance, digits);

         if(!trade.Sell(LotSize, _Symbol, bid, sl, tp, "MA Candle Cross Sell"))
            Print("Sell order failed. Error: ", GetLastError());
        }
     }

   // STEP 6: Store values for next tick comparison
   prevCandleClose = currentCandleClose;
   prevMA          = currentMA;
  }
//+------------------------------------------------------------------+